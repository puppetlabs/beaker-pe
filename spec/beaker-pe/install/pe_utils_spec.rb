require 'spec_helper'
require 'scooter'

class ClassMixedWithDSLInstallUtils
  include Beaker::DSL::InstallUtils
  include Beaker::DSL::Wrappers
  include Beaker::DSL::Helpers
  include Beaker::DSL::Structure
  include Beaker::DSL::Roles
  include Beaker::DSL::Patterns
  include Beaker::DSL::PE

  attr_accessor :hosts, :metadata, :options, :logger

  def initialize
    @metadata = {}
    @options = {}
  end

  # Because some the methods now actually call out to the `step` method, we need to
  # mock out `metadata` that is initialized in a test case.
  def metadata
    @metadata ||= {}
  end
end

describe ClassMixedWithDSLInstallUtils do
  # Neutralize BEAKER_PE_RUN_IN_PARALLEL and BEAKER_PE_SKIP_SERVICES_CONF_AGENT_RUN
  # and pin RUBY_PLATFORM to a non-macOS value for every example in this file, so
  # that pre-existing specs asserting the defaults (:run_in_parallel => true and the
  # services.conf run) are not affected by whatever a developer happens to
  # have exported in their shell or by running the suite on a Mac (where the default
  # is serial). Examples that exercise the macOS default stub RUBY_PLATFORM to darwin.
  before do
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with('BEAKER_PE_RUN_IN_PARALLEL').and_return(nil)
    allow(ENV).to receive(:[]).with('BEAKER_PE_SKIP_SERVICES_CONF_AGENT_RUN').and_return(nil)
    stub_const('RUBY_PLATFORM', 'x86_64-linux')
  end

  let(:presets)       { Beaker::Options::Presets.new }
  let(:opts)          { presets.presets.merge(presets.env_vars) }
  let(:basic_hosts)   { make_hosts( { :pe_ver => '3.0',
                                      :platform => 'linux',
                                      :roles => [ 'agent' ],
                                      :type => 'pe'}, 6 ) }
  let(:hosts)         { basic_hosts[0][:roles] = ['master', 'database', 'dashboard']
                        basic_hosts[1][:platform] = 'windows'
                        basic_hosts[2][:platform] = 'osx-10.9-x86_64'
                        basic_hosts[3][:platform] = 'eos'
                        basic_hosts[4][:platform] = 'sles'
                        basic_hosts[5][:platform] = 'solaris'
                        basic_hosts  }
  let(:hosts_sorted)  { [ hosts[1], hosts[0], hosts[2], hosts[3], hosts[4], hosts[5] ] }
  let(:winhost)       { make_host( 'winhost', { :platform => 'windows',
                                                :pe_ver => '3.0',
                                                :type => 'pe',
                                                :working_dir => '/tmp' } ) }
  let(:machost)       { make_host( 'machost', { :platform => 'osx-10.9-x86_64',
                                                :pe_ver => '3.0',
                                                :type => 'pe',
                                                :working_dir => '/tmp' } ) }
  let(:unixhost)      { make_host( 'unixhost', { :platform => 'linux',
                                                 :pe_ver => '3.0',
                                                 :type => 'pe',
                                                 :working_dir => '/tmp',
                                                 :dist => 'puppet-enterprise-3.1.0-rc0-230-g36c9e5c-debian-7-i386' } ) }
  let(:eoshost)       { make_host( 'eoshost', { :platform => 'eos',
                                                :pe_ver => '3.0',
                                                :type => 'pe',
                                                :working_dir => '/tmp',
                                                :dist => 'puppet-enterprise-3.7.1-rc0-78-gffc958f-eos-4-i386' } ) }
  let(:sles11host)    { make_host( 'sles11', { :platform => 'sles',
                                               :pe_ver => '3.0',
                                               :type => 'pe',
                                               :working_dir => '/tmp'} ) }
  let(:el7host)       { make_host( 'el7', { :platform => 'el-7-x86_64',
                                               :pe_ver => '3.0',
                                               :type => 'pe',
                                               :working_dir => '/tmp'} ) }
  let(:solaris10host) { make_host( 'sol10', { :platform => 'solaris-10-sparc',
                                                 :pe_ver => '3.0',
                                                 :type => 'pe',
                                                 :working_dir => '/tmp'} ) }
  let(:lei_hosts)     { make_hosts( { :pe_ver => '3.0',
                                      :platform => 'linux',
                                      :roles => [ 'agent' ],
                                      :type => 'pe'}, 5 ) }
  let(:lb_test_hosts) { lei_hosts[0][:roles] = ['master', 'database', 'dashboard']
                        lei_hosts[1][:roles] = ['loadbalancer', 'lb_connect']
                        lei_hosts[2][:roles] = ['compile_master']
                        lei_hosts[3][:roles] = ['frictionless', 'lb_connect']
                        lei_hosts[3][:working_dir] = '/tmp'
                        lei_hosts[4][:roles] = ['pe_compiler']
                        lei_hosts }

  let(:logger) do
    logger = double('logger').as_null_object
    allow(logger).to receive(:with_indent).and_yield
    logger
  end

  before(:each) do
    subject.logger = logger
  end

  context '#install_puppet_agent_pe_promoted_repo_on' do

    it 'will read a redirect if necessary' do
      # Only test the function under test attempts to read the redirect; skip
      # the rest of function by bailing early after that attempt has been verified
      # by raising this special exception
      class SpecialRedirectTestException < StandardError
      end
      opts[:pe_promoted_builds_url] = 'https://mycooltesturl.com'
      allow(Net::HTTP).to receive(:start).with('mycooltesturl.com').and_return('http://mycooltesturlredirect.com/puppet-agent-el-9-x86_64.tar.gz')
      allow(subject).to receive(:fetch_http_file).with('http://mycooltesturlredirect.com', 'puppet-agent-el-9-x86_64.tar.gz', 'tmp/repo_configs/el').and_raise(SpecialRedirectTestException)
      allow(subject).to receive(:sanitize_opts).and_return(opts)

      test_host = Beaker::Host.create("test", {platform: 'el-9-x86_64'}, opts)
      test_host['platform'] = Beaker::Platform.new(test_host['platform'])
      expect{subject.install_puppet_agent_pe_promoted_repo_on([test_host], opts)}.to raise_error(SpecialRedirectTestException)
    end
  end

  context 'AGENT_DOWNLOADS_URL' do
    it 'points at the internal agent-downloads host' do
      expect(Beaker::DSL::InstallUtils::PEUtils::AGENT_DOWNLOADS_URL)
        .to eq('http://agent-downloads.delivery.puppetlabs.net/puppet-agent')
    end
  end

  context '#fetch_promoted_agent_with_fallback' do
    let(:download_file) { 'puppet-agent-el-8-x86_64.tar.gz' }
    let(:release_path)  { 'https://pm.puppet.com/v2/agent/2023.8.3/8.11.0/repos' }
    let(:s3_base)       { 'https://s3.amazonaws.com/puppet-agents/puppet-agent/8.11.0/repos' }
    let(:agent_dl_base) { 'http://agent-downloads.delivery.puppetlabs.net/puppet-agent/8.11.0/repos' }

    before do
      # HEAD on the pm.puppet.com URL resolves (via 302) to the S3 promoted mirror.
      allow(Net::HTTP).to receive(:start).with('pm.puppet.com')
        .and_return("#{s3_base}/#{download_file}")
    end

    it 'fetches from the primary mirror when the package is present' do
      expect(subject).to receive(:fetch_http_file)
        .with(s3_base, download_file, 'tmp/repo_configs/el')
      expect(subject).not_to receive(:fetch_http_file)
        .with(a_string_including('agent-downloads'), anything, anything)

      subject.fetch_promoted_agent_with_fallback(release_path, '', download_file, 'tmp/repo_configs/el', '8.11.0')
    end

    it 'falls back to agent-downloads on a 404' do
      allow(subject).to receive(:fetch_http_file)
        .with(s3_base, download_file, 'tmp/repo_configs/el')
        .and_raise("Failed to fetch_remote_file '#{s3_base}/#{download_file}' (404 Not Found)")
      expect(subject).to receive(:fetch_http_file)
        .with(agent_dl_base, download_file, 'tmp/repo_configs/el')

      subject.fetch_promoted_agent_with_fallback(release_path, '', download_file, 'tmp/repo_configs/el', '8.11.0')
    end

    it 're-raises non-404 fetch errors without falling back' do
      allow(subject).to receive(:fetch_http_file)
        .with(s3_base, download_file, 'tmp/repo_configs/el')
        .and_raise('Failed to fetch_remote_file (500 Server Error)')
      expect(subject).not_to receive(:fetch_http_file)
        .with(a_string_including('agent-downloads'), anything, anything)

      expect {
        subject.fetch_promoted_agent_with_fallback(release_path, '', download_file, 'tmp/repo_configs/el', '8.11.0')
      }.to raise_error(/500/)
    end

    it 'preserves the /windows suffix in the fallback URL' do
      win_file         = 'puppet-agent-x64.msi'
      win_release_path = 'https://pm.puppet.com/v2/agent/2023.8.3/8.11.0/repos/windows'
      win_s3_base      = "#{s3_base}/windows"
      win_dl_base      = "#{agent_dl_base}/windows"
      allow(Net::HTTP).to receive(:start).with('pm.puppet.com')
        .and_return("#{win_s3_base}/#{win_file}")
      allow(subject).to receive(:fetch_http_file)
        .with(win_s3_base, win_file, 'tmp/repo_configs/windows')
        .and_raise("Failed to fetch_remote_file '#{win_s3_base}/#{win_file}' (404 Not Found)")
      expect(subject).to receive(:fetch_http_file)
        .with(win_dl_base, win_file, 'tmp/repo_configs/windows')

      subject.fetch_promoted_agent_with_fallback(win_release_path, '/windows', win_file, 'tmp/repo_configs/windows', '8.11.0')
    end
  end

  context '#prep_host_for_upgrade' do

    it 'sets per host options before global options' do
      opts['pe_upgrade_ver'] = 'options-specific-var'
      hosts.each do |host|
        host['pe_upgrade_dir'] = 'host-specific-pe-dir'
        host['pe_upgrade_ver'] = 'host-specific-pe-ver'
        subject.prep_host_for_upgrade(host, opts, 'argument-specific-pe-dir')
        expect(host['pe_dir']).to eq('host-specific-pe-dir')
        expect(host['pe_ver']).to eq('host-specific-pe-ver')
      end
    end

    it 'sets global options when no host options are available' do
      opts['pe_upgrade_ver'] = 'options-specific-var'
      hosts.each do |host|
        host['pe_upgrade_dir'] = nil
        host['pe_upgrade_ver'] = nil
        subject.prep_host_for_upgrade(host, opts, 'argument-specific-pe-dir')
        expect(host['pe_dir']).to eq('argument-specific-pe-dir')
        expect(host['pe_ver']).to eq('options-specific-var')
      end
    end

    it 'calls #load_pe_version when neither global or host options are present' do
      opts['pe_upgrade_ver'] = nil
      hosts.each do |host|
        host['pe_upgrade_dir'] = nil
        host['pe_upgrade_ver'] = nil
        expect( Beaker::Options::PEVersionScraper ).to receive(:load_pe_version).and_return('file_version')
        subject.prep_host_for_upgrade(host, opts, 'argument-specific-pe-dir')
        expect(host['pe_ver']).to eq('file_version')
        expect(host['pe_dir']).to eq('argument-specific-pe-dir')
      end
    end
  end

  context '#configure_pe_defaults_on' do
    it 'uses aio paths for hosts of role aio' do
      hosts.each do |host|
        host[:pe_ver] = nil
        host[:version] = nil
        host[:roles] = host[:roles] | ['aio']
      end
      expect(subject).to receive(:add_pe_defaults_on).exactly(hosts.length).times
      expect(subject).to receive(:add_aio_defaults_on).exactly(hosts.length).times
      expect(subject).to receive(:add_puppet_paths_on).exactly(hosts.length).times

      subject.configure_pe_defaults_on( hosts )
    end

    it 'uses pe paths for hosts of type pe' do
      hosts.each do |host|
        host[:type] = 'pe'
      end
      expect(subject).to receive(:add_pe_defaults_on).exactly(hosts.length).times
      expect(subject).to receive(:add_aio_defaults_on).never
      expect(subject).to receive(:add_puppet_paths_on).exactly(hosts.length).times

      subject.configure_pe_defaults_on( hosts )
    end

    it 'uses aio paths for hosts of type aio' do
      hosts.each do |host|
        host[:pe_ver] = nil
        host[:version] = nil
        host[:type] = 'aio'
      end
      expect(subject).to receive(:add_aio_defaults_on).exactly(hosts.length).times
      expect(subject).to receive(:add_puppet_paths_on).exactly(hosts.length).times

      subject.configure_pe_defaults_on( hosts )
    end

    it 'uses no paths for hosts with no type' do
      hosts.each do |host|
        host[:type] = nil
      end
      expect(subject).to receive(:add_pe_defaults_on).never
      expect(subject).to receive(:add_aio_defaults_on).never
      expect(subject).to receive(:add_puppet_paths_on).never

      subject.configure_pe_defaults_on( hosts )
    end

    it 'uses aio paths for hosts of version >= 4.0' do
      hosts.each do |host|
        host[:pe_ver] = '4.0'
        end
      expect(subject).to receive(:add_pe_defaults_on).exactly(hosts.length).times
      expect(subject).to receive(:add_aio_defaults_on).exactly(hosts.length).times
      expect(subject).to receive(:add_puppet_paths_on).exactly(hosts.length).times

      subject.configure_pe_defaults_on( hosts )
    end

    it 'uses pe paths for hosts of version < 4.0' do
      hosts.each do |host|
        host[:pe_ver] = '3.8'
      end
      expect(subject).to receive(:add_pe_defaults_on).exactly(hosts.length).times
      expect(subject).to receive(:add_aio_defaults_on).never
      expect(subject).to receive(:add_puppet_paths_on).exactly(hosts.length).times

      subject.configure_pe_defaults_on( hosts )
    end

  end

  describe 'sorted_hosts' do
    it 'can reorder so that the master comes first' do
      allow( subject ).to receive( :hosts ).and_return( hosts_sorted )
      expect( subject.sorted_hosts ).to be === hosts
    end

    it 'leaves correctly ordered hosts alone' do
      allow( subject ).to receive( :hosts ).and_return( hosts )
      expect( subject.sorted_hosts ).to be === hosts
    end

    it 'does not allow nil entries' do
      allow( subject ).to receive( :options ).and_return( { :masterless => true } )
      masterless_host = [basic_hosts[0]]
      allow( subject ).to receive( :hosts ).and_return( masterless_host )
      expect( subject.sorted_hosts ).to be === masterless_host
    end
  end

  describe 'loadbalancer_connecting_agents' do
    it 'no hosts are chosen if there are no agents with lb_connect role' do
      allow( subject ).to receive(:hosts).and_return([])
    end
    it 'chooses agents with lb_connect role' do
      allow( subject ).to receive(:lb_test_hosts).and_return([lb_test_hosts[3]])
    end

  end

  describe 'get_lb_downloadhost' do
    it 'choose lb_connect loadbalancer as downloadhost, if there is one' do
      allow( subject ).to receive(:lb_test_hosts[3]).and_return([lb_test_hosts[1]])
    end
    it 'if there is no lb_connect loadbalancer, return master' do
      lei_hosts[1][:roles] = ['loadbalancer']
      allow( subject ).to receive(:lb_test_hosts[3]).and_return([lb_test_hosts[0]])
    end
  end

  describe 'frictionless_agent_installer_cmd' do
    let(:host) do
      the_host = unixhost.dup
      the_host['roles'] = ['frictionless']
      the_host
    end

    before(:each) do
      expect( subject ).to receive( :master ).and_return( 'testmaster' )
    end

    it 'generates a unix PE frictionless install command without cert verification' do
      expecting = [
        "FRICTIONLESS_TRACE='true'",
        "export FRICTIONLESS_TRACE",
        "cd /tmp && curl -O --tlsv1 -k https://testmaster:8140/packages/current/install.bash && bash install.bash"
      ].join("; ")

      expect( subject.frictionless_agent_installer_cmd( host, {}, '2016.4.0' ) ).to eq(expecting)
    end

    it 'generates a unix PE frictionless install command with cert verification' do
      host['use_puppet_ca_cert'] = true
      expecting = [
        "FRICTIONLESS_TRACE='true'",
        "export FRICTIONLESS_TRACE",
        "cd /tmp && curl -O --tlsv1 --cacert /etc/puppetlabs/puppet/ssl/certs/ca.pem https://testmaster:8140/packages/current/install.bash && bash install.bash"
      ].join("; ")

      expect( subject.frictionless_agent_installer_cmd( host, {}, '2016.4.0' ) ).to eq(expecting)
    end

    it 'generates a unix PE frictionless install command without cert verification on aix' do
      host['platform'] = 'aix-61-power'
      expecting = [
        "FRICTIONLESS_TRACE='true'",
        "export FRICTIONLESS_TRACE",
        "cd /tmp && curl -O --tlsv1 -k https://testmaster:8140/packages/current/install.bash && bash install.bash"
      ].join("; ")

      expect( subject.frictionless_agent_installer_cmd( host, {}, '2016.4.0' ) ).to eq(expecting)
    end

    it 'generates a PS1 frictionless install command for windows' do
      host['platform'] = 'windows-2012-64'
      protocol = ''
      expecting = "powershell -NoProfile -NonInteractive -NoLogo -ExecutionPolicy Bypass -c \"" +
                  [
                    "cd /tmp",
                    "#{protocol}",
                    "[Net.ServicePointManager]::ServerCertificateValidationCallback = {\\$true}",
                    "\\$webClient = New-Object System.Net.WebClient",
                    "\\$webClient.DownloadFile('https://testmaster:8140/packages/current/install.ps1', '/tmp/install.ps1')",
                    "/tmp/install.ps1 -verbose "
                  ].join(";") +
                  "\""
      expect( subject.frictionless_agent_installer_cmd( host, {}, '2016.4.0' ) ).to eq(expecting)
    end

    it 'generates a PS1 frictionless install command for windows' do
      host['platform'] = 'windows-2012-64'
      host['puppetpath'] = '/PuppetLabs/puppet/etc'
      host['use_puppet_ca_cert'] = true
      protocol = ''
      expecting = "powershell -NoProfile -NonInteractive -NoLogo -ExecutionPolicy Bypass -c \"" +
      [
        "cd /tmp",
        "#{protocol}",
        "\\$callback = {param(\\$sender,[System.Security.Cryptography.X509Certificates.X509Certificate]\\$certificate,[System.Security.Cryptography.X509Certificates.X509Chain]\\$chain,[System.Net.Security.SslPolicyErrors]\\$sslPolicyErrors)",
        "\\$CertificateType=[System.Security.Cryptography.X509Certificates.X509Certificate2]",
        "\\$CACert=\\$CertificateType::CreateFromCertFile('/PuppetLabs/puppet/etc/ssl/certs/ca.pem') -as \\$CertificateType",
        "\\$chain.ChainPolicy.ExtraStore.Add(\\$CACert)",
        "return \\$chain.Build(\\$certificate)}",
        "[Net.ServicePointManager]::ServerCertificateValidationCallback = \\$callback",
        "\\$webClient = New-Object System.Net.WebClient",
        "\\$webClient.DownloadFile('https://testmaster:8140/packages/current/install.ps1', '#{host['working_dir']}/install.ps1')",
        "/tmp/install.ps1 -verbose -UsePuppetCA"
      ].join(";") +
      "\""
      expect( subject.frictionless_agent_installer_cmd( host, {}, '2016.4.0' ) ).to eq(expecting)
    end

    it 'generates a PS1 frictionless install command for windows with Tls12 protocol' do
      host['platform'] = 'windows-20012-64'
      protocol = '[System.Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12'
      expecting = "powershell -NoProfile -NonInteractive -NoLogo -ExecutionPolicy Bypass -c \"" +
                  [
                    "cd /tmp",
                    "#{protocol}",
                    "[Net.ServicePointManager]::ServerCertificateValidationCallback = {\\$true}",
                    "\\$webClient = New-Object System.Net.WebClient",
                    "\\$webClient.DownloadFile('https://testmaster:8140/packages/current/install.ps1', '/tmp/install.ps1')",
                    "/tmp/install.ps1 -verbose "
                  ].join(";") +
                  "\""
      expect( subject.frictionless_agent_installer_cmd( host, {}, '2019.1.0' ) ).to eq(expecting)
    end

    it 'generates a PS1 frictionless install command for windows-2008 without Tls12 protocol' do
      host['platform'] = 'windows-2008-64'
      protocol = ''
      expecting = "powershell -NoProfile -NonInteractive -NoLogo -ExecutionPolicy Bypass -c \"" +
                  [
                    "cd /tmp",
                    "#{protocol}",
                    "[Net.ServicePointManager]::ServerCertificateValidationCallback = {\\$true}",
                    "\\$webClient = New-Object System.Net.WebClient",
                    "\\$webClient.DownloadFile('https://testmaster:8140/packages/current/install.ps1', '/tmp/install.ps1')",
                    "/tmp/install.ps1 -verbose "
                  ].join(";") +
                  "\""
      expect( subject.frictionless_agent_installer_cmd( host, {}, '2019.1.0' ) ).to eq(expecting)
    end

    it 'generates a frictionless install command with loadbalancer as download host' do
      hosts = lb_test_hosts
      expect( subject ).to receive( :get_lb_downloadhost ).with(lb_test_hosts[3]).and_return( 'testloadbalancer' )
      expecting = [
        "FRICTIONLESS_TRACE='true'",
        "export FRICTIONLESS_TRACE",
        "cd /tmp && curl -O --tlsv1 -k https://testloadbalancer:8140/packages/current/install.bash && bash install.bash"
      ].join("; ")

      expect( subject.frictionless_agent_installer_cmd( lb_test_hosts[3], {}, '2016.4.0' ) ).to eq(expecting)
    end

    it 'generates a unix PE frictionless install command without the puppet service debug flag if installing on an older version of PE' do
      host[:puppet_service_debug_flag] = true
      expecting = [
        "FRICTIONLESS_TRACE='true'",
        "export FRICTIONLESS_TRACE",
        "cd /tmp && curl -O --tlsv1 -k https://testmaster:8140/packages/current/install.bash && bash install.bash"
      ].join("; ")

      expect( subject.frictionless_agent_installer_cmd( host, {}, '2016.4.0' ) ).to eq(expecting)
    end

    it 'generates a unix PE frictionless install command with the puppet service debug flag if installing 2018.1.0' do
      host[:puppet_service_debug_flag] = true
      expecting = [
        "FRICTIONLESS_TRACE='true'",
        "export FRICTIONLESS_TRACE",
        "cd /tmp && curl -O --tlsv1 -k https://testmaster:8140/packages/current/install.bash && bash install.bash --puppet-service-debug"
      ].join("; ")

      expect( subject.frictionless_agent_installer_cmd( host, {}, '2018.1.0' ) ).to eq(expecting)
    end
    it 'generates a unix PE frictionless install command with no --tlsv1 flag if installing 2019.1.0' do
      expecting = [
        "FRICTIONLESS_TRACE='true'",
        "export FRICTIONLESS_TRACE",
        "cd /tmp && curl -O -k https://testmaster:8140/packages/current/install.bash && bash install.bash"
      ].join("; ")

      expect( subject.frictionless_agent_installer_cmd( host, {}, '2019.1.0' ) ).to eq(expecting)
    end
    it 'generates a unix PE frictionless install command with --tlsv1 flag if installing 2019.1.0 on solaris10' do
      host[:platform] = 'solaris-10-i386'
      expecting = [
        "FRICTIONLESS_TRACE='true'",
        "export FRICTIONLESS_TRACE",
        "cd /tmp && curl -O --tlsv1 -k https://testmaster:8140/packages/current/install.bash && bash install.bash"
      ].join("; ")

      expect( subject.frictionless_agent_installer_cmd( host, {}, '2019.1.0' ) ).to eq(expecting)
    end
    it 'generates a unix PE frictionless install command with --tlsv1 flag if installing 2019.1.0 on solaris11' do
      host[:platform] = 'solaris-11-i386'
      expecting = [
        "FRICTIONLESS_TRACE='true'",
        "export FRICTIONLESS_TRACE",
        "cd /tmp && curl -O --tlsv1 -k https://testmaster:8140/packages/current/install.bash && bash install.bash"
      ].join("; ")

      expect( subject.frictionless_agent_installer_cmd( host, {}, '2019.1.0' ) ).to eq(expecting)
    end
  end

  describe 'install_ca_cert_on' do
    let(:host) do
      the_host = unixhost.dup
      the_host['roles'] = ['frictionless']
      the_host
    end

    before(:each) do
      allow( subject ).to receive( :master ).and_return( 'testmaster' )
    end

    it 'installs ca.pem if use_puppet_ca_cert is true' do
      host['use_puppet_ca_cert'] = true
      host['puppetpath'] = '/etc/puppetlabs/puppet'
      expect(Dir).to receive(:mktmpdir).with('master_ca_cert').and_return('/tmp/master_ca_cert_random')
      expect(subject).to receive(:on).with(host, 'mkdir -p /etc/puppetlabs/puppet/ssl/certs')
      expect(subject).to receive(:scp_from).with('testmaster', '/etc/puppetlabs/puppet/ssl/certs/ca.pem', %r{/tmp/master_ca_cert_random})
      expect(subject).to receive(:scp_to).with(host, %r{/tmp/master_ca_cert_random/ca.pem}, '/etc/puppetlabs/puppet/ssl/certs')
      expect( subject.install_ca_cert_on(host, {}) )
    end

    it 'does nothing if use_puppet_ca_cert is false' do
      expect( subject.install_ca_cert_on(host, {}) ).to be_nil
    end
  end

  describe 'installer_cmd' do

    it 'generates a unix PE install command for a unix host' do
      the_host = unixhost.dup
      the_host['pe_installer'] = 'puppet-enterprise-installer'
      the_host['pe_installer_conf_setting'] = '-a /tmp/answers'
      expect( subject.installer_cmd( the_host, {} ) ).to be === "cd /tmp/puppet-enterprise-3.1.0-rc0-230-g36c9e5c-debian-7-i386 && ./puppet-enterprise-installer -a /tmp/answers"
    end

    it 'generates a unix PE frictionless install command for a unix host with role "frictionless"' do
      allow( subject ).to receive( :master ).and_return( 'testmaster' )
      the_host = unixhost.dup
      the_host['pe_ver'] = '3.8.0'
      the_host['pe_installer'] = 'puppet-enterprise-installer'
      the_host['roles'] = ['frictionless']
      expect( subject.installer_cmd( the_host, {} ) ).to be ===  "FRICTIONLESS_TRACE='true'; export FRICTIONLESS_TRACE; cd /tmp && curl -O --tlsv1 -k https://testmaster:8140/packages/current/install.bash && bash install.bash"
    end

    it 'generates a unix PE frictionless install command for a unix host with role "frictionless" and "frictionless_options"' do
      allow( subject ).to receive( :master ).and_return( 'testmaster' )
      the_host = unixhost.dup
      the_host['pe_ver'] = '3.8.0'
      the_host['pe_installer'] = 'puppet-enterprise-installer'
      the_host['roles'] = ['frictionless']
      the_host['frictionless_options'] = { 'main' => { 'dns_alt_names' => 'puppet' } }
      expect( subject.installer_cmd( the_host, {} ) ).to be ===  "FRICTIONLESS_TRACE='true'; export FRICTIONLESS_TRACE; cd /tmp && curl -O --tlsv1 -k https://testmaster:8140/packages/current/install.bash && bash install.bash main:dns_alt_names=puppet"
    end

    it 'generates a osx PE install command for a osx host' do
      the_host = machost.dup
      the_host['pe_installer'] = 'puppet-enterprise-installer'
      expect( subject.installer_cmd( the_host, {} ) ).to be === "cd /tmp && hdiutil attach .dmg && installer -pkg /Volumes/puppet-enterprise-3.0/puppet-enterprise-installer-3.0.pkg -target /"
    end

    it 'calls the EOS PE install command for an EOS host' do
      the_host = eoshost.dup
      expect( the_host ).to receive( :install_from_file ).with( /swix$/ )
      subject.installer_cmd( the_host, {} )
    end

    it 'generates a unix PE install command in verbose for a unix host when pe_debug is enabled' do
      the_host = unixhost.dup
      the_host['pe_installer'] = 'puppet-enterprise-installer'
      the_host['pe_installer_conf_setting'] = '-a /tmp/answers'
      the_host[:pe_debug] = true
      expect( subject.installer_cmd( the_host, {} ) ).to be === "cd /tmp/puppet-enterprise-3.1.0-rc0-230-g36c9e5c-debian-7-i386 && ./puppet-enterprise-installer -D -a /tmp/answers"
    end

    it 'generates a osx PE install command in verbose for a osx host when pe_debug is enabled' do
      the_host = machost.dup
      the_host['pe_installer'] = 'puppet-enterprise-installer'
      the_host[:pe_debug] = true
      expect( subject.installer_cmd( the_host, {} ) ).to be === "cd /tmp && hdiutil attach .dmg && installer -verboseR -pkg /Volumes/puppet-enterprise-3.0/puppet-enterprise-installer-3.0.pkg -target /"
    end

    it 'generates a unix PE frictionless install command in verbose for a unix host with role "frictionless" and pe_debug is enabled' do
      allow( subject ).to receive( :master ).and_return( 'testmaster' )
      the_host = unixhost.dup
      the_host['pe_ver'] = '3.8.0'
      the_host['pe_installer'] = 'puppet-enterprise-installer'
      the_host['roles'] = ['frictionless']
      the_host[:pe_debug] = true
      expect( subject.installer_cmd( the_host, {} ) ).to be === "FRICTIONLESS_TRACE='true'; export FRICTIONLESS_TRACE; cd /tmp && curl -O --tlsv1 -k https://testmaster:8140/packages/current/install.bash && bash -x install.bash"
    end
  end

  describe 'run_puppet_on_non_infrastructure_nodes' do
    let(:monolithic) { make_host('monolithic', :pe_ver => '2016.4', :platform => 'el-7-x86_64', :roles => [ 'master', 'database', 'dashboard' ]) }
    let(:el_agent) { make_host('agent', :pe_ver => '2016.4', :platform => 'el-7-x86_64', :roles => ['frictionless']) }
    let(:deb_agent) { make_host('agent', :pe_ver => '2016.4', :platform => 'debian-7-x86_64', :roles => ['frictionless']) }
    let(:master) { make_host('master', :pe_ver => '2016.4', :platform => 'el-7-x86_64', :roles => [ 'master']) }
    let(:database) { make_host('database', :pe_ver => '2016.4', :platform => 'el-7-x86_64', :roles => [ 'database']) }
    let(:dashboard) { make_host('dashboard', :pe_ver => '2016.4', :platform => 'el-7-x86_64', :roles => [ 'dashboard']) }
    it 'runs puppet on non-infra nodes with a monolithic master' do
      expect(subject).to receive(:on).with([el_agent, deb_agent], proc {|cmd| cmd.command == "puppet agent"}, hash_including(:run_in_parallel => true)).once
      expect(subject).to receive(:on).with([monolithic], proc {|cmd| cmd.command == "puppet agent"}, hash_including(:run_in_parallel => true)).never
      subject.run_puppet_on_non_infrastructure_nodes([monolithic, el_agent, deb_agent])
    end
    it 'runs puppet on non-infra nodes with a split topology' do
      expect(subject).to receive(:on).with([el_agent, deb_agent], proc {|cmd| cmd.command == "puppet agent"}, hash_including(:run_in_parallel => true)).once
      expect(subject).to receive(:on).with([master], proc {|cmd| cmd.command == "puppet agent"}, hash_including(:run_in_parallel => true)).never
      expect(subject).to receive(:on).with([database], proc {|cmd| cmd.command == "puppet agent"}, hash_including(:run_in_parallel => true)).never
      expect(subject).to receive(:on).with([dashboard], proc {|cmd| cmd.command == "puppet agent"}, hash_including(:run_in_parallel => true)).never
      subject.run_puppet_on_non_infrastructure_nodes([master, database, dashboard, el_agent, deb_agent])
    end
  end

  describe '#run_puppet_on_non_infrastructure_nodes parallel wiring' do
    let(:master)   { make_host('master', :pe_ver => '2016.4', :platform => 'el-7-x86_64', :roles => ['master', 'database', 'dashboard']) }
    let(:el_agent) { make_host('agent', :pe_ver => '2016.4', :platform => 'el-7-x86_64', :roles => ['frictionless']) }

    before do
      allow(ENV).to receive(:[]).and_call_original
      allow(ENV).to receive(:[]).with('BEAKER_PE_RUN_IN_PARALLEL').and_return(nil)
    end

    it 'passes run_in_parallel => false when the option disables it' do
      subject.options[:pe_run_in_parallel] = false
      expect(subject).to receive(:on).with(
        [el_agent],
        anything,
        hash_including(:run_in_parallel => false)
      ).once
      subject.run_puppet_on_non_infrastructure_nodes([master, el_agent])
    end

    it 'passes run_in_parallel => true by default' do
      expect(subject).to receive(:on).with(
        [el_agent],
        anything,
        hash_including(:run_in_parallel => true)
      ).once
      subject.run_puppet_on_non_infrastructure_nodes([master, el_agent])
    end
  end

  describe 'install_via_msi?' do
    it 'returns true if pe_version is before PE 2016.4.0' do
      the_host = winhost.dup
      the_host['roles'] = ['frictionless']
      the_host['pe_ver'] = '2015.2.3'
      expect(subject.install_via_msi?(the_host)).to eq(true)
    end

    it 'returns nil if pe_version is PE 2016.4.0 or newer' do
      the_host = winhost.dup
      the_host['roles'] = ['frictionless']
      the_host['pe_ver'] = '2016.4.2'
      expect(subject.install_via_msi?(the_host)).to be nil
    end

    it 'returns true if pe_version is 2016.4.0 and platform is windows-2008r2 bug' do
      the_host = winhost.dup
      the_host['roles'] = ['frictionless']
      the_host['platform'] = 'windows-2008r2'
      the_host['pe_ver'] = '2016.4.0'
      expect(subject.install_via_msi?(the_host)).to eq(true)
    end

    it 'returns false if pe_version is 2016.4.3 and platform is windows-2008r2 bug' do
      the_host = winhost.dup
      the_host['roles'] = ['frictionless']
      the_host['platform'] = 'windows-2008r2'
      the_host['pe_ver'] = '2016.4.3'
      expect(subject.install_via_msi?(the_host)).to eq(false)
    end

    it 'returns true if pe_version is 2016.5.1 and platform is windows-2008r2 bug' do
      the_host = winhost.dup
      the_host['roles'] = ['frictionless']
      the_host['platform'] = 'windows-2008r2'
      the_host['pe_ver'] = '2016.5.1'
      expect(subject.install_via_msi?(the_host)).to eq(true)
    end

    it 'returns false if pe_version is 2017.1.0 and platform is windows-2008r2 bug' do
      the_host = winhost.dup
      the_host['roles'] = ['frictionless']
      the_host['platform'] = 'windows-2008r2'
      the_host['pe_ver'] = '2017.1.0'
      expect(subject.install_via_msi?(the_host)).to eq(false)
    end

  end

  describe '#pe_run_in_parallel?' do
    before do
      # Default: pretend the env var is unset unless a specific example sets it.
      allow(ENV).to receive(:[]).and_call_original
      allow(ENV).to receive(:[]).with('BEAKER_PE_RUN_IN_PARALLEL').and_return(nil)
    end

    context 'with no option and no env var' do
      it 'defaults to true off macOS' do
        stub_const('RUBY_PLATFORM', 'x86_64-linux')
        expect(subject.send(:pe_run_in_parallel?)).to eq(true)
      end

      it 'defaults to false on macOS' do
        stub_const('RUBY_PLATFORM', 'x86_64-darwin21')
        expect(subject.send(:pe_run_in_parallel?)).to eq(false)
      end
    end

    context 'with the :pe_run_in_parallel option' do
      it 'returns false when the option is false' do
        subject.options[:pe_run_in_parallel] = false
        expect(subject.send(:pe_run_in_parallel?)).to eq(false)
      end

      it 'returns true when the option is true' do
        subject.options[:pe_run_in_parallel] = true
        expect(subject.send(:pe_run_in_parallel?)).to eq(true)
      end
    end

    context 'with the BEAKER_PE_RUN_IN_PARALLEL env var set' do
      %w[1 true yes TRUE Yes].each do |truthy|
        it "returns true for #{truthy.inspect}" do
          allow(ENV).to receive(:[]).with('BEAKER_PE_RUN_IN_PARALLEL').and_return(truthy)
          expect(subject.send(:pe_run_in_parallel?)).to eq(true)
        end
      end

      %w[0 false no off].each do |falsey|
        it "returns false for #{falsey.inspect}" do
          allow(ENV).to receive(:[]).with('BEAKER_PE_RUN_IN_PARALLEL').and_return(falsey)
          expect(subject.send(:pe_run_in_parallel?)).to eq(false)
        end
      end

      it 'overrides the option (env true beats option false)' do
        subject.options[:pe_run_in_parallel] = false
        allow(ENV).to receive(:[]).with('BEAKER_PE_RUN_IN_PARALLEL').and_return('1')
        expect(subject.send(:pe_run_in_parallel?)).to eq(true)
      end

      it 'overrides the option (env false beats option true)' do
        subject.options[:pe_run_in_parallel] = true
        allow(ENV).to receive(:[]).with('BEAKER_PE_RUN_IN_PARALLEL').and_return('0')
        expect(subject.send(:pe_run_in_parallel?)).to eq(false)
      end

      it 'falls through to the default when the env var is empty' do
        allow(ENV).to receive(:[]).with('BEAKER_PE_RUN_IN_PARALLEL').and_return('')
        expect(subject.send(:pe_run_in_parallel?)).to eq(true)
      end
    end
  end

  describe '#skip_services_conf_agent_run_setting' do
    def skip_setting
      subject.send(:skip_services_conf_agent_run_setting).first
    end

    it 'names the env var and its value as the source' do
      allow(ENV).to receive(:[]).with('BEAKER_PE_SKIP_SERVICES_CONF_AGENT_RUN').and_return(' yes ')
      expect(subject.send(:skip_services_conf_agent_run_setting)).to eq([true, 'BEAKER_PE_SKIP_SERVICES_CONF_AGENT_RUN is set ("yes")'])
    end

    it 'names the option and its value as the source' do
      subject.options[:pe_skip_services_conf_agent_run] = 'on'
      expect(subject.send(:skip_services_conf_agent_run_setting)).to eq([true, 'the :pe_skip_services_conf_agent_run option is set ("on")'])
    end

    # The file-level before block leaves the env var unset unless an example sets it.
    it 'defaults to false, with no source, when nothing is set' do
      expect(subject.send(:skip_services_conf_agent_run_setting)).to eq([false, nil])
    end

    context 'with the :pe_skip_services_conf_agent_run option' do
      it 'returns true when the option is true' do
        subject.options[:pe_skip_services_conf_agent_run] = true
        expect(skip_setting).to eq(true)
      end

      it 'returns false when the option is false' do
        subject.options[:pe_skip_services_conf_agent_run] = false
        expect(skip_setting).to eq(false)
      end

      { 'true' => true, ' Yes ' => true, 'false' => false, '0' => false }.each do |value, expected|
        it "parses the string #{value.inspect} like the env var (#{expected})" do
          subject.options[:pe_skip_services_conf_agent_run] = value
          expect(skip_setting).to eq(expected)
        end
      end

      it 'shows a non-string value as given when it is not recognized' do
        subject.options[:pe_skip_services_conf_agent_run] = :ture
        expect { skip_setting }.to raise_error(ArgumentError, /option = :ture is not recognized/)
      end

      { 1 => true, 0 => false, :yes => true }.each do |value, expected|
        it "parses the non-string value #{value.inspect} like a string (#{expected})" do
          subject.options[:pe_skip_services_conf_agent_run] = value
          expect(skip_setting).to eq(expected)
        end
      end

      it 'treats an empty string as unset' do
        subject.options[:pe_skip_services_conf_agent_run] = ' '
        expect(skip_setting).to eq(false)
      end

      it 'raises on an unrecognized string' do
        subject.options[:pe_skip_services_conf_agent_run] = 'bogus'
        expect { skip_setting }.to raise_error(ArgumentError, /:pe_skip_services_conf_agent_run option = "bogus" is not recognized/)
      end
    end

    context 'with the BEAKER_PE_SKIP_SERVICES_CONF_AGENT_RUN env var' do
      %w[1 true yes on TRUE Yes].each do |truthy|
        it "returns true for #{truthy.inspect}" do
          allow(ENV).to receive(:[]).with('BEAKER_PE_SKIP_SERVICES_CONF_AGENT_RUN').and_return(truthy)
          expect(skip_setting).to eq(true)
        end
      end

      %w[0 false no off].each do |falsey|
        it "returns false for #{falsey.inspect}, overriding a true option" do
          subject.options[:pe_skip_services_conf_agent_run] = true
          allow(ENV).to receive(:[]).with('BEAKER_PE_SKIP_SERVICES_CONF_AGENT_RUN').and_return(falsey)
          expect(skip_setting).to eq(false)
        end
      end

      it 'overrides the option (env true beats option false)' do
        subject.options[:pe_skip_services_conf_agent_run] = false
        allow(ENV).to receive(:[]).with('BEAKER_PE_SKIP_SERVICES_CONF_AGENT_RUN').and_return('1')
        expect(skip_setting).to eq(true)
      end

      it 'does not validate the option when the env var decides' do
        subject.options[:pe_skip_services_conf_agent_run] = 'bogus'
        allow(ENV).to receive(:[]).with('BEAKER_PE_SKIP_SERVICES_CONF_AGENT_RUN').and_return('0')
        expect(skip_setting).to eq(false)
      end

      it 'falls through to the option when the env var is empty' do
        subject.options[:pe_skip_services_conf_agent_run] = true
        allow(ENV).to receive(:[]).with('BEAKER_PE_SKIP_SERVICES_CONF_AGENT_RUN').and_return('')
        expect(skip_setting).to eq(true)
      end

      it 'ignores surrounding whitespace' do
        allow(ENV).to receive(:[]).with('BEAKER_PE_SKIP_SERVICES_CONF_AGENT_RUN').and_return(" 1\n")
        expect(skip_setting).to eq(true)
      end

      it 'falls through to the option when the env var is only whitespace' do
        subject.options[:pe_skip_services_conf_agent_run] = true
        allow(ENV).to receive(:[]).with('BEAKER_PE_SKIP_SERVICES_CONF_AGENT_RUN').and_return("  ")
        expect(skip_setting).to eq(true)
      end

      %w[ture enable].each do |value|
        it "raises on the unrecognized value #{value.inspect} instead of silently keeping the run" do
          subject.options[:pe_skip_services_conf_agent_run] = true
          allow(ENV).to receive(:[]).with('BEAKER_PE_SKIP_SERVICES_CONF_AGENT_RUN').and_return(value)
          expect { skip_setting }.to raise_error(ArgumentError, /BEAKER_PE_SKIP_SERVICES_CONF_AGENT_RUN = #{value.inspect} is not recognized; use 1\/true\/yes\/on or 0\/false\/no\/off/)
        end
      end
    end
  end

  describe 'higgs installer' do
    let(:host) { unixhost }
    let(:higgs_regex) { %r{cd .* ; nohup \./puppet-enterprise-installer <<<#{higgs_answer} .*} }
    before(:each) do
      host['pe_installer'] = 'puppet-enterprise-installer'
    end

    def prep_host(host)
      allow(subject).to receive(:sleep)
      allow(host).to receive(:tmpdir).and_return('/tmp')
      allow(subject).to receive(:fetch_pe)
      expect(subject).to receive(:on).with(host, higgs_regex, opts).once
      result = double(Beaker::Result, :stdout => 'Please go to https://somewhere in your browser to continue installation')
      expect(subject).to receive(:on).with(host, %r{cd .* && cat .*}, anything)
        .and_return(result)
    end

    context 'for legacy installer' do
      let(:higgs_answer) { 'Y' }

      context 'the higgs_installer_cmd' do
        it 'returns correct command to invoke Higgs' do
          expect(subject.higgs_installer_cmd(host)).to match(higgs_regex)
        end
      end

      context 'the do_higgs_install' do
        it 'submits the correct installer cmd to invoke Higgs' do
          prep_host(host)
          subject.do_higgs_install(host, opts)
        end
      end
    end

    context 'for meep installer' do
      let(:higgs_answer) { '1' }

      before(:each) do
        host['pe_ver'] = '2016.2.0'
      end

      context 'the higgs_installer_cmd' do
        it 'submits correct command to invoke Higgs' do
          subject.prepare_host_installer_options(host)
          expect(subject.higgs_installer_cmd(host)).to match(higgs_regex)
        end
      end

      context 'the do_higgs_install' do
        it 'submits the correct installer cmd to invoke Higgs' do
          prep_host(host)
          subject.do_higgs_install(host, opts)
        end
      end
    end
  end

  describe 'prepare_host_installer_options' do
    let(:legacy_settings) do
      {
        :pe_installer_conf_file => '/tmp/answers',
        :pe_installer_conf_setting => '-a /tmp/answers',
      }
    end
    let(:meep_settings) do
      {
        :pe_installer_conf_file => '/tmp/pe.conf',
        :pe_installer_conf_setting => '-c /tmp/pe.conf',
      }
    end
    let(:host) { unixhost }

    before(:each) do
      host['pe_ver'] = pe_ver
      subject.prepare_host_installer_options(host)
    end

    def slice_installer_options(host)
      host.host_hash.select { |k,v| [ :pe_installer_conf_file, :pe_installer_conf_setting].include?(k) }
    end
  end

  RSpec.shared_examples 'test flag' do |flag_name|
    let(:feature_flag) { nil }
    let(:environment_feature_flag) { nil }
    let(:answers) do
      {
        :answers => {
          'feature_flags' => {
            flag_name => feature_flag,
          },
        },
      }
    end
    let(:options) do
      feature_flag.nil? ?
        opts :
        opts.merge(answers)
    end
    let(:host) { unixhost }

    before(:each) do
      subject.options = options
      if !environment_feature_flag.nil?
        ENV[flag_name.upcase] = environment_feature_flag
      end
    end

    after(:each) do
      ENV.delete(flag_name.upcase)
    end

    it { expect(subject.send(method, old_behavior_version, options)).to eq(false) }
    it { expect(subject.send(method, threshold_version, options)).to eq(false) }

    context 'feature flag false' do
      let(:feature_flag) { false }

      it { expect(subject.send(method, old_behavior_version, options)).to eq(false) }
      it { expect(subject.send(method, threshold_version, options)).to eq(false) }
    end

    context 'feature flag true' do
      let(:feature_flag) { true }

      it { expect(subject.send(method, old_behavior_version, options)).to eq(false) }
      it { expect(subject.send(method, threshold_version, options)).to eq(true) }
    end

    context 'environment feature flag true' do
      let(:environment_feature_flag) { 'true' }

      it { expect(subject.send(method, old_behavior_version, options)).to eq(false) }
      it { expect(subject.send(method, threshold_version, options)).to eq(true) }

      context 'answers feature flag false' do
        let(:feature_flag) { false }

        it { expect(subject.send(method, old_behavior_version, options)).to eq(false) }
        it { expect(subject.send(method, threshold_version, options)).to eq(false) }
      end
    end

    context 'environment feature flag false' do
      let(:environment_feature_flag) { 'false' }

      it { expect(subject.send(method, old_behavior_version, options)).to eq(false) }
      it { expect(subject.send(method, threshold_version, options)).to eq(false) }

      context 'answers feature flag true' do
        let(:feature_flag) { true }

        it { expect(subject.send(method, old_behavior_version, options)).to eq(false) }
        it { expect(subject.send(method, threshold_version, options)).to eq(true) }
      end
    end
  end

  describe 'use_meep_for_classification?' do
    let(:old_behavior_version) { '2018.1.0' }
    let(:threshold_version) { '2018.2.0' }
    let(:method) { 'use_meep_for_classification?' }

    include_examples('test flag', 'meep_classification')
  end

  describe 'manage_puppet_service?' do
    let(:old_behavior_version) { '2017.3.0' }
    let(:threshold_version) { '2018.1.0' }
    let(:method) { 'manage_puppet_service?' }

    include_examples('test flag', 'pe_modules_next')
  end

  describe 'generate_installer_conf_file_for' do
    let(:master) { hosts.first }

    it 'generates a legacy answer file if < 2016.2.0' do
      master['pe_installer_conf_file'] = '/tmp/answers'
      expect(subject).to receive(:create_remote_file).with(
        master,
        '/tmp/answers',
        %r{q_install=y.*q_puppetmaster_certname=#{master}}m
      )
      expect(subject).to receive(:get_mco_setting).and_return({})
      subject.generate_installer_conf_file_for(master, hosts, opts)
    end

    it 'generates a meep config file if >= 2016.2.0' do
      master['pe_installer_conf_file'] = '/tmp/pe.conf'
      master['pe_ver'] = '2016.2.0'
      expect(subject).to receive(:create_remote_file).with(
        master,
        '/tmp/pe.conf',
        %r{\{.*"puppet_enterprise::puppet_master_host": "#{master.hostname}"}m
      )
      expect(subject).to receive(:get_mco_setting).and_return({})
      subject.generate_installer_conf_file_for(master, hosts, opts)
    end
  end

  describe 'register_feature_flags!' do
    it 'does nothing if no flag is set' do
      expect(subject.register_feature_flags!(opts)).to eq(opts)
      expect(opts[:answers]).to be_nil
    end

    context 'with flag set' do
      before(:each) do
        ENV['PE_MODULES_NEXT'] = 'true'
      end

      after(:each) do
        ENV.delete('PE_MODULES_NEXT')
      end

      it 'updates answers' do
        expect(subject.register_feature_flags!(opts)).to match(opts.merge({
          :answers => {
            :feature_flags => {
              :pe_modules_next => true
            }
          }
        }))
      end

      context 'and answer explicitly set' do
        let(:answers) do
          {
            :answers => {
              'feature_flags' => {
                'pe_modules_next' => false
              }
            }
          }
        end

        before(:each) do
          opts.merge!(answers)
        end

        it 'keeps explicit setting' do
          expect(subject.register_feature_flags!(opts)).to match(opts.merge(answers))
        end
      end
    end
  end

  describe 'feature_flag?' do

    context 'without :answers' do
      it 'is nil for pe_modules_next' do
        expect(subject.feature_flag?('pe_modules_next', opts)).to eq(nil)
        expect(subject.feature_flag?(:pe_modules_next, opts)).to eq(nil)
      end
    end

    context 'with :answers but no flag' do
      before(:each) do
        opts[:answers] = {}
      end

      it 'is nil for pe_modules_next' do
        expect(subject.feature_flag?('pe_modules_next', opts)).to eq(nil)
        expect(subject.feature_flag?(:pe_modules_next, opts)).to eq(nil)
      end
    end

    context 'with answers set' do
      let(:options) do
        opts.merge(
          :answers => {
            'feature_flags' => {
              'pe_modules_next' => flag
            }
          }
        )
      end

      context 'false' do
        let(:flag) { false }
        it { expect(subject.feature_flag?('pe_modules_next', options)).to eq(false) }
        it { expect(subject.feature_flag?(:pe_modules_next, options)).to eq(false) }
      end

      context 'true' do
        let(:flag) { true }
        it { expect(subject.feature_flag?('pe_modules_next', options)).to eq(true) }
        it { expect(subject.feature_flag?(:pe_modules_next, options)).to eq(true) }

        context 'as string' do
          let(:flag) { 'true' }
          it { expect(subject.feature_flag?('pe_modules_next', options)).to eq(true) }
          it { expect(subject.feature_flag?(:pe_modules_next, options)).to eq(true) }
        end
      end
    end
  end

  describe 'setup_beaker_answers_opts' do
    let(:opts) { {} }
    let(:host) { hosts.first }

    context 'for legacy installer' do
      it 'adds option for bash format' do
        expect(subject.setup_beaker_answers_opts(host, opts)).to eq(
          opts.merge(
            :format => :bash,
            :include_legacy_database_defaults => false,
            :answers => {},
          )
        )
      end
    end

    context 'for meep installer' do
      before(:each) do
        host['pe_ver'] = '2016.2.0'
      end

      it 'adds option for hiera format' do
        expect(subject.setup_beaker_answers_opts(host, opts)).to eq(
          opts.merge(
            :format => :hiera,
            :include_legacy_database_defaults => false,
            :answers => { :meep_schema_version => '1.0' },
          )
        )
      end

      context 'with pe-modules-next' do
        let(:options) do
          opts.merge(
            :answers => {
              :feature_flags => {
                :pe_modules_next => true
              }
            }
          )
        end

        it 'sets meep_schema_version 1.0' do
          expect(subject.setup_beaker_answers_opts(host, options)).to eq(
            options.merge(
              :format => :hiera,
              :include_legacy_database_defaults => false,
              :answers => {
                :feature_flags => {
                  :pe_modules_next => true
                },
                :meep_schema_version => '1.0',
              }
            )
          )
        end
      end

      context 'with meep-classification' do
        let(:options) do
          opts.merge(
            :answers => {
              :feature_flags => {
                :meep_classification => true
              }
            }
          )
        end

        it 'adds meep_schema_version 2.0' do
          expect(subject.setup_beaker_answers_opts(host, options)).to eq(
            options.merge(
              :format => :hiera,
              :include_legacy_database_defaults => false,
              :answers => {
                :feature_flags => {
                  :meep_classification => true
                },
                :meep_schema_version => '2.0',
              }
            )
          )
        end
      end

      context 'when upgrading' do
        let(:opts) { { :type => :upgrade } }

        context 'from meep' do
          it 'sets legacy password defaults false' do
            host['pe_ver'] = '2016.2.1'
            host['previous_pe_ver'] = '2016.2.0'
            expect(subject.setup_beaker_answers_opts(host, opts)).to eq(
              opts.merge(
                :format => :hiera,
                :include_legacy_database_defaults => false,
                :answers => {
                  :meep_schema_version => '1.0',
                }
              )
            )
          end
        end

        context 'from legacy' do
          it 'sets legacy password defaults to true' do
            host['previous_pe_ver'] = '3.8.5'
            expect(subject.setup_beaker_answers_opts(host, opts)).to eq(
              opts.merge(
                :format => :hiera,
                :include_legacy_database_defaults => true,
                :answers => {
                  :meep_schema_version => '1.0',
                }
              )
            )
          end
        end
      end
    end
  end

  describe 'ignore_gpg_key_warning_on_hosts' do
    let(:on_cmd) { "echo 'APT { Get { AllowUnauthenticated \"1\"; }; };' >> /etc/apt/apt.conf" }
    let(:deb_host) do
      host = hosts.first
      host['platform'] = 'debian'
      host
    end

    context 'mixed platforms' do
      before(:each) do
        hosts[0]['platform'] = 'centos'
        hosts[1]['platform'] = 'debian'
        hosts[2]['platform'] = 'ubuntu'
      end

      it 'does nothing on el platforms' do
        expect(subject).not_to receive(:on).with(hosts[0], on_cmd)
        subject.ignore_gpg_key_warning_on_hosts(hosts, opts)
      end

      it 'adds in apt ignore gpg-key warning' do
        expect(subject).to receive(:on).with(hosts[1], on_cmd)
        expect(subject).to receive(:on).with(hosts[2], on_cmd)
        subject.ignore_gpg_key_warning_on_hosts(hosts, opts)
      end
    end

    context 'mixed pe_versions' do
      before(:each) do
        hosts[0]['platform'] = 'debian'
        hosts[0]['pe_ver'] = '2016.4.0'
        hosts[1]['platform'] = 'debian'
        hosts[1]['pe_ver'] = '3.8.4'
      end

      it 'adds apt gpg-key ignore to required hosts' do
        expect(subject).not_to receive(:on).with(hosts[0], on_cmd)
        expect(subject).to receive(:on).with(hosts[1], on_cmd)
        subject.ignore_gpg_key_warning_on_hosts(hosts, opts)
      end
    end

    context 'PE versions earlier than 3.8.7' do
      ['3.3.2', '3.7.3', '3.8.2', '3.8.4', '3.8.5', '3.8.6'].each do |pe_ver|
        it "Adds apt gpg-key ignore on PE #{pe_ver}" do
          deb_host['pe_ver'] = pe_ver
          expect(subject).to receive(:on).with(deb_host, on_cmd)
          subject.ignore_gpg_key_warning_on_hosts(hosts, opts)
        end
      end
    end

    context 'PE versions between 2015.2.0 and 2016.2.1' do
      ['2015.2.0', '2015.3.1', '2016.1.2', '2016.2.1'].each do |pe_ver|
        it "Adds apt gpg-key ignore on PE #{pe_ver}" do
          deb_host['pe_ver'] = pe_ver
          expect(subject).to receive(:on).with(deb_host, on_cmd)
          subject.ignore_gpg_key_warning_on_hosts(hosts, opts)
        end
      end
    end

    ['2016.4.0', '2016.5.1', '2017.1.0'].each do |pe_ver|
      context "PE #{pe_ver}" do
        it 'does nothing' do
          deb_host['pe_ver'] = pe_ver
          expect(subject).not_to receive(:on).with(deb_host, on_cmd)
          subject.ignore_gpg_key_warning_on_hosts(hosts, opts)
        end
      end
    end
  end

  describe 'fetch_pe' do

    it 'can push a local PE .tar.gz to a host and unpack it' do
      allow( File ).to receive( :directory? ).and_return( true )
      allow( File ).to receive( :exists? ).and_return( true )
      allow( File ).to receive( :exist? ).and_return( true )
      unixhost['pe_dir'] = '/local/file/path'
      allow( subject ).to receive( :scp_to ).and_return( true )

      path = unixhost['pe_dir']
      filename = unixhost['dist']
      extension = '.tar.gz'
      expect( subject ).to receive( :scp_to ).with( unixhost, "#{ path }/#{ filename }#{ extension }", "#{ unixhost['working_dir'] }/#{ filename }#{ extension }" ).once
      expect( subject ).to receive( :on ).with( unixhost, /gunzip/ ).once
      expect( subject ).to receive( :on ).with( unixhost, "cd #{ unixhost['working_dir'] }; tar -xvf #{ filename }.tar && rm -f #{ filename }.tar" ).once
      subject.fetch_pe( [unixhost], {} )
    end

    it 'can download a PE .tar from a URL to a host and unpack it' do
      allow( File ).to receive( :directory? ).and_return( false ) #is not local
      allow( subject ).to receive( :link_exists? ) { |arg| arg !~ /.tar.gz/ }
      zero_exit_code_mock = Object.new
      allow(zero_exit_code_mock).to receive(:exit_code).and_return(0)
      allow( subject ).to receive( :on ).and_return( zero_exit_code_mock )

      unixhost['pe_dir'] = '/local/file/path'
      path = unixhost['pe_dir']
      filename = unixhost['dist']
      extension = '.tar'
      expect( subject )
        .to receive( :on )
              .with( unixhost, "cd #{ unixhost['working_dir'] }; curl --fail --location --output #{ filename }#{ extension } #{ path }/#{ filename }#{ extension }", anything ).once
      expect( subject )
        .to receive( :on )
              .with( unixhost, "cd #{ unixhost['working_dir'] }; tar -xvf #{ filename }#{ extension } && rm -f #{ filename }#{ extension }" ).once
      subject.fetch_pe( [unixhost], {} )
    end

    it 'can download a PE .tar from a URL to #fetch_and_push_pe' do
      allow( File ).to receive( :directory? ).and_return( false )
      allow( subject ).to receive( :link_exists? ) { |arg| arg !~ /.tar.gz/ }

      zero_exit_code_mock = Object.new
      allow(zero_exit_code_mock).to receive(:exit_code).and_return(0)
      allow( subject ).to receive( :on ).and_return( zero_exit_code_mock )

      filename = unixhost['dist']
      extension = '.tar'
      expect( subject )
        .to receive( :fetch_and_push_pe )
              .with( unixhost, anything, filename, extension ).once
      expect( subject )
        .to receive( :on )
              .with( unixhost, "cd #{ unixhost['working_dir'] }; cat #{ filename }#{ extension }", anything )
              .once
      subject.fetch_pe( [unixhost], {:fetch_local_then_push_to_host => true} )
    end

    it 'can download a PE .tar.gz from a URL to a host and unpack it' do
      allow( File ).to receive( :directory? ).and_return( false ) #is not local
      allow( subject ).to receive( :link_exists? ).and_return( true ) #is a tar.gz

      zero_exit_code_mock = Object.new
      allow(zero_exit_code_mock).to receive(:exit_code).and_return(0)
      allow( subject ).to receive( :on ).and_return( zero_exit_code_mock )

      path = unixhost['pe_dir']
      filename = unixhost['dist']
      extension = '.tar.gz'
      expect( subject )
        .to receive( :on )
              .with( unixhost, "cd #{ unixhost['working_dir'] }; curl --fail --location --output #{ filename }#{ extension } #{ path }/#{ filename }#{ extension }", anything ).once
      expect( subject )
        .to receive( :on )
              .with( unixhost, "cd #{ unixhost['working_dir'] }; tar -xvf #{ filename }#{ extension } && rm -f #{ filename }#{ extension }" ).once
      subject.fetch_pe( [unixhost], {} )
    end

    it 'can download a PE .tar.gz from a URL to #fetch_and_push_pe' do
      allow( File ).to receive( :directory? ).and_return( false )
      allow( subject ).to receive( :link_exists? ).and_return( true )
      zero_exit_code_mock = Object.new
      allow(zero_exit_code_mock).to receive(:exit_code).and_return(0)
      allow( subject ).to receive( :on ).and_return( zero_exit_code_mock )

      filename = unixhost['dist']
      extension = '.tar.gz'
      expect( subject ).to receive( :fetch_and_push_pe ).with( unixhost, anything, filename, extension ).once
      expect( subject ).to receive( :on ).with( unixhost, "cd #{ unixhost['working_dir'] }; cat #{ filename }#{ extension }", anything ).once
      subject.fetch_pe( [unixhost], {:fetch_local_then_push_to_host => true} )
    end

    it 'calls the host method to get an EOS .swix file from a URL' do
      allow( File ).to receive( :directory? ).and_return( false ) #is not local
      allow( subject ).to receive( :link_exists? ).and_return( true ) #skip file check

      expect( eoshost ).to receive( :get_remote_file ).with( /swix$/ ).once
      subject.fetch_pe( [eoshost], {} )
    end

    it 'can push a local PE package to a windows host' do
      allow( File ).to receive( :directory? ).and_return( true ) #is local
      allow( File ).to receive( :exists? ).and_return( true ) #is present
      winhost['dist'] = 'puppet-enterprise-3.0'
      allow( subject ).to receive( :scp_to ).and_return( true )

      path = winhost['pe_dir']
      filename = "puppet-enterprise-#{ winhost['pe_ver'] }"
      extension = '.msi'
      expect( subject ).to receive( :scp_to ).with( winhost, "#{ path }/#{ filename }#{ extension }", "#{ winhost['working_dir'] }/#{ filename }#{ extension }" ).once
      subject.fetch_pe( [winhost], {} )

    end

    it 'can download a PE dmg from a URL to a mac host' do
      allow( File ).to receive( :directory? ).and_return( false ) #is not local
      allow( subject ).to receive( :link_exists? ).and_return( true ) #is  not local
      allow( subject ).to receive( :on ).and_return( true )

      path = machost['pe_dir']
      filename = "#{ machost['dist'] }"
      extension = '.dmg'
      expect( subject ).to receive( :on ).with( machost, "cd #{ machost['working_dir'] }; curl -L -O #{ path }/#{ filename }#{ extension }" ).once
      subject.fetch_pe( [machost], {} )
    end

    it 'can push a PE dmg to a mac host' do
      allow( File ).to receive( :directory? ).and_return( true ) #is local
      allow( File ).to receive( :exists? ).and_return( true ) #is present
      allow( subject ).to receive( :scp_to ).and_return( true )

      path = machost['pe_dir']
      filename = "#{ machost['dist'] }"
      extension = '.dmg'
      expect( subject ).to receive( :scp_to ).with( machost, "#{ path }/#{ filename }#{ extension }", "#{ machost['working_dir'] }/#{ filename }#{ extension }" ).once
      subject.fetch_pe( [machost], {} )
    end

    it "does nothing for a frictionless agent for PE >= 3.2.0" do
      unixhost['roles'] << 'frictionless'
      unixhost['pe_ver'] = '3.2.0'

      expect( subject).to_not receive(:scp_to)
      expect( subject).to_not receive(:on)
      subject.fetch_pe( [unixhost], {} )
    end
  end

  describe "#determine_install_type" do
    let(:monolithic) { make_host('monolithic', :pe_ver => '2016.4', :roles => [ 'master', 'database', 'dashboard' ]) }
    let(:master) { make_host('master', :pe_ver => '2016.4', :roles => [ 'master' ]) }
    let(:puppetdb) { make_host('puppetdb', :pe_ver => '2016.4', :roles => [ 'database' ]) }
    let(:console) { make_host('console', :pe_ver => '2016.4', :roles => [ 'dashboard' ]) }
    let(:agent) { make_host('agent', :pe_ver => '2016.4', :roles => ['frictionless']) }
    let(:pe_postgres) { make_host('pe_postgres', :pe_ver => '2016.4', :roles => [ 'pe_postgres' ]) }

    it 'identifies a monolithic install with frictionless agents' do
      hosts = [monolithic, agent, agent, agent]
      expect(subject.determine_install_type(hosts, {})).to eq(:simple_monolithic)
    end

    it 'identifies a monolithic install without frictionless agents' do
      expect(subject.determine_install_type([monolithic], {})).to eq(:simple_monolithic)
    end

    it 'identifies a split install with frictionless agents' do
      hosts = [master, puppetdb, console, agent, agent, agent]
      expect(subject.determine_install_type(hosts, {})).to eq(:simple_split)
    end

    it 'identifies a split install without frictionless agents' do
      hosts = [master, puppetdb, console]
      expect(subject.determine_install_type(hosts, {})).to eq(:simple_split)
    end

    it 'identifies an install with multiple agent versions as generic' do
      new_agent = make_host('agent', :pe_ver => '2017.2', :roles => ['frictionless'])
      hosts = [monolithic, agent, new_agent]
      expect(subject.determine_install_type(hosts, {})).to eq(:generic)
    end

    it 'identifies an upgrade as generic' do
      hosts = [monolithic, agent, agent, agent]
      expect(subject.determine_install_type(hosts, {:type => :upgrade})).to eq(:generic)
    end

    it 'identifies an upgrade with postgres as pe_managed_postgres' do
      hosts = [master, puppetdb, console, pe_postgres]
      expect(subject.determine_install_type(hosts, {:type => :upgrade})).to eq(:pe_managed_postgres)
    end

    it 'identifies a legacy PE version as generic' do
      old_monolithic = make_host('monolithic', :pe_ver => '3.8', :roles => [ 'master', 'database', 'dashboard' ])
      old_agent = make_host('agent', :pe_ver => '3.8', :roles => ['frictionless'])
      hosts = [old_monolithic, old_agent, old_agent, old_agent]
      expect(subject.determine_install_type(hosts, {})).to eq(:generic)
    end

    it 'identifies a non-standard install as generic' do
      hosts = [monolithic, master, agent, agent, agent]
      expect(subject.determine_install_type(hosts, {})).to eq(:generic)
    end

    it 'identifies an install that requires windows msi install as generic' do
      win_agent = make_host('agent', :pe_ver => '2016.4.0', :platform => 'win-2008r2', :roles => ['frictionless'])
      hosts = [monolithic, agent, win_agent]
      expect(subject.determine_install_type(hosts, {})).to eq(:generic)
    end

    it 'identifies a monolithic install with an external postgres node install as pe_managed_postgres' do
      hosts = [monolithic, pe_postgres]
      expect(subject.determine_install_type(hosts, {})).to eq(:pe_managed_postgres)
    end

    it 'identifies a split install with an external postgres node install as pe_managed_postgres' do
      hosts = [master, puppetdb, console, pe_postgres]
      expect(subject.determine_install_type(hosts, {})).to eq(:pe_managed_postgres)
    end
  end

  describe 'is_expected_pe_postgres_failure? method' do
    let(:mono_master) { make_host('mono_master', :pe_ver => '2017.2', :platform => 'ubuntu-16.04-x86_64', :roles => ['master', 'database', 'dashboard']) }

    let(:zero_exit_code_mock) do
      mock = Object.new
      allow(mock).to receive(:exit_code).and_return(0)
      mock
    end
    let(:one_exit_code_mock) do
      mock = Object.new
      allow(mock).to receive(:exit_code).and_return(1)
      mock
    end

    def stub_installer_log_greps(all_but: nil)
      @installer_log_file_name = Beaker::Result.new( {}, '' )
      @installer_log_file_name.stdout = "installer_log_name"
      allow(subject).to receive(:on).with(mono_master, "ls -1t /var/log/puppetlabs/installer | head -n1").and_return(@installer_log_file_name)

      patterns = ["The operation could not be completed because RBACs database has not been initialized",
        "Timeout waiting for the database pool to become ready",
        "Systemd (start|restart) for pe-\\S+ failed",
        "Execution of.*service pe-console-services.*: Reload timed out after 120 seconds",
        "Connection refused"]

      patterns.each do |pattern|
        result = (pattern == all_but) ? zero_exit_code_mock : one_exit_code_mock
        allow(subject).to receive(:on).with(mono_master, "grep -E '#{pattern}' /var/log/puppetlabs/installer/installer_log_name", :acceptable_exit_codes=>[0, 1]).and_return(result)
      end
    end

    it 'will return true if it is the RBAC database string matcher' do
      stub_installer_log_greps(all_but: "The operation could not be completed because RBACs database has not been initialized")
      expect(subject.is_expected_pe_postgres_failure?(mono_master)). to eq(true)
    end

    it 'will return true if it is the database pool timeout string matcher' do
      stub_installer_log_greps(all_but: "Timeout waiting for the database pool to become ready")
      expect(subject.is_expected_pe_postgres_failure?(mono_master)). to eq(true)
    end

    it 'will return true if it is the systemd start/restart of a pe-* service failure matcher (e.g. pe-console-services, pe-puppetdb, pe-puppetserver)' do
      stub_installer_log_greps(all_but: "Systemd (start|restart) for pe-\\S+ failed")
      expect(subject.is_expected_pe_postgres_failure?(mono_master)). to eq(true)
    end

    it 'will return true if it is the console-services reload timeout string matcher' do
      stub_installer_log_greps(all_but: "Execution of.*service pe-console-services.*: Reload timed out after 120 seconds")
      expect(subject.is_expected_pe_postgres_failure?(mono_master)). to eq(true)
    end

    it 'will return true if it is the connection refused matcher' do
      stub_installer_log_greps(all_but: "Connection refused")
      expect(subject.is_expected_pe_postgres_failure?(mono_master)). to eq(true)
    end

    it 'will return false if no error messages are matched' do
      stub_installer_log_greps
      expect(subject.is_expected_pe_postgres_failure?(mono_master)). to eq(false)
    end

    it 'logs which pattern made the failure count as expected' do
      stub_installer_log_greps(all_but: "Connection refused")
      allow(subject.logger).to receive(:notify)
      expect(subject.logger).to receive(:notify).with(%r{Tolerating the initial master install failure on .*/var/log/puppetlabs/installer/installer_log_name matches 'Connection refused'}).once
      expect(subject.is_expected_pe_postgres_failure?(mono_master)).to eq(true)
    end

    it 'does not log a tolerated failure when no pattern is matched' do
      stub_installer_log_greps
      expect(subject.logger).not_to receive(:notify).with(/Tolerating the initial master install failure/)
      expect(subject.is_expected_pe_postgres_failure?(mono_master)).to eq(false)
    end
  end

  describe 'do_install_pe_with_pe_managed_external_postgres with an agent' do
    let(:mono_master) { make_host('mono_master', :pe_ver => '2017.2', :platform => 'ubuntu-16.04-x86_64', :roles => ['master', 'database', 'dashboard']) }
    let(:pe_postgres) { make_host('pe_postgres', :pe_ver => '2017.2', :platform => 'el-7-x86_64', :roles => ['pe_postgres', 'agent']) }
    let(:split_master) { make_host('mono_master', :pe_ver => '2017.2', :platform => 'ubuntu-16.04-x86_64', :roles => ['master', 'agent']) }
    let(:split_database) { make_host('split_database', :pe_ver => '2017.2', :platform => 'ubuntu-16.04-x86_64', :roles => ['database', 'agent']) }
    let(:split_console) { make_host('mono_master', :pe_ver => '2017.2', :platform => 'ubuntu-16.04-x86_64', :roles => ['dashboard', 'agent']) }
    let(:agent) { make_host('agent', :pe_ver => '2017.2', :platform => 'el-7-x86_64', :packaging_platform => 'el-7-x86_64', :roles => ['agent'])}

    it 'will do a monolithic installation of PE with an external postgres that is managed by PE' do
      allow(subject).to receive(:fetch_pe).with([mono_master, pe_postgres], {}).and_return(true)
      allow(subject).to receive(:master).and_return(mono_master)
      allow(subject).to receive(:database).and_return(mono_master)
      allow(subject).to receive(:dashboard).and_return(mono_master)
      allow(subject).to receive(:pe_postgres).and_return(pe_postgres)

      allow(subject).to receive(:original_pe_ver).and_return('2017.2')
      allow(subject).to receive(:prepare_host_installer_options).exactly(2).times
      allow(subject).to receive(:setup_pe_conf).exactly(2).times

      #installer command on master is called twice on install
      allow(subject).to receive(:execute_installer_cmd).with(mono_master, {}).twice
      allow(subject).to receive(:execute_installer_cmd).with(pe_postgres, {}).once

      allow(subject).to receive(:stop_agent_on).and_return(true)
      expect(subject).to receive(:stop_agent_on).with([mono_master, pe_postgres], :run_in_parallel => true).once

      allow(subject).to receive(:on).with(mono_master, "puppet agent -t", :acceptable_exit_codes=>[0, 2]).exactly(3).times
      allow(subject).to receive(:on).with(pe_postgres, "puppet agent -t", :acceptable_exit_codes=> [0, 2]).once

      allow(subject).to receive(:install_agents_only_on).with([agent], {})
      allow(subject).to receive(:run_puppet_on_non_infrastructure_nodes).with([agent])

      expect{ subject.do_install_pe_with_pe_managed_external_postgres([mono_master, pe_postgres, agent], {}) }.not_to raise_error
    end

    context 'puppet runs on the master after install' do
      before :each do
        allow(subject).to receive(:fetch_pe).with([mono_master, pe_postgres], {}).and_return(true)
        allow(subject).to receive(:master).and_return(mono_master)
        allow(subject).to receive(:database).and_return(mono_master)
        allow(subject).to receive(:dashboard).and_return(mono_master)
        allow(subject).to receive(:pe_postgres).and_return(pe_postgres)
        allow(subject).to receive(:original_pe_ver).and_return('2017.2')
        allow(subject).to receive(:prepare_host_installer_options)
        allow(subject).to receive(:setup_pe_conf)
        allow(subject).to receive(:execute_installer_cmd)
        allow(subject).to receive(:stop_agent_on).and_return(true)
        allow(subject).to receive(:on).with(pe_postgres, "puppet agent -t", :acceptable_exit_codes => [0, 2])
        allow(subject).to receive(:install_agents_only_on).with([agent], {})
        allow(subject).to receive(:run_puppet_on_non_infrastructure_nodes).with([agent])
        allow(subject).to receive(:step).and_call_original
      end

      it 'runs puppet three times on the master by default, including the services.conf run' do
        expect(subject).to receive(:on).with(mono_master, "puppet agent -t", :acceptable_exit_codes => [0, 2]).exactly(3).times
        # The services.conf run must come after the agents are installed and run
        expect(subject).to receive(:install_agents_only_on).with([agent], {}).ordered
        expect(subject).to receive(:run_puppet_on_non_infrastructure_nodes).with([agent]).ordered
        expect(subject).to receive(:step).with(/populate services\.conf/).ordered.and_call_original
        allow(subject.logger).to receive(:notify)
        expect(subject.logger).not_to receive(:notify).with(/(Skipping|Keeping) the services\.conf/)
        subject.do_install_pe_with_pe_managed_external_postgres([mono_master, pe_postgres, agent], {})
      end

      it 'logs which setting kept the services.conf run when the env var overrides the option' do
        subject.options[:pe_skip_services_conf_agent_run] = true
        allow(ENV).to receive(:[]).with('BEAKER_PE_SKIP_SERVICES_CONF_AGENT_RUN').and_return('0')
        expect(subject).to receive(:on).with(mono_master, "puppet agent -t", :acceptable_exit_codes => [0, 2]).exactly(3).times
        expect(subject).to receive(:step).with(/populate services\.conf/).and_call_original
        allow(subject.logger).to receive(:notify)
        expect(subject.logger).to receive(:notify).with(/\AKeeping the services\.conf puppet run on the primary \(PE-19054\) because BEAKER_PE_SKIP_SERVICES_CONF_AGENT_RUN is set \("0"\)\.\z/).once
        subject.do_install_pe_with_pe_managed_external_postgres([mono_master, pe_postgres, agent], {})
      end

      it 'skips only the services.conf run when BEAKER_PE_SKIP_SERVICES_CONF_AGENT_RUN is set' do
        allow(ENV).to receive(:[]).with('BEAKER_PE_SKIP_SERVICES_CONF_AGENT_RUN').and_return('true')
        expect(subject).to receive(:on).with(mono_master, "puppet agent -t", :acceptable_exit_codes => [0, 2]).twice
        expect(subject).to receive(:run_puppet_on_non_infrastructure_nodes).with([agent])
        expect(subject).to receive(:step).with(/setup mcollective and pxp-agent/).and_call_original
        expect(subject).not_to receive(:step).with(/populate services\.conf/)
        allow(subject.logger).to receive(:notify)
        expect(subject.logger).to receive(:notify).with(/Skipping the services\.conf puppet run on the primary \(PE-19054\) because BEAKER_PE_SKIP_SERVICES_CONF_AGENT_RUN is set \("true"\)\. On PE without PE-49346, services\.conf may be incomplete/).once
        subject.do_install_pe_with_pe_managed_external_postgres([mono_master, pe_postgres, agent], {})
      end

      it 'rejects an unrecognized value before any host work when called directly' do
        allow(ENV).to receive(:[]).with('BEAKER_PE_SKIP_SERVICES_CONF_AGENT_RUN').and_return('ture')
        expect(subject).not_to receive(:prepare_hosts)
        expect(subject).not_to receive(:execute_installer_cmd)
        expect { subject.do_install_pe_with_pe_managed_external_postgres([mono_master, pe_postgres, agent], {}) }.to raise_error(ArgumentError, /BEAKER_PE_SKIP_SERVICES_CONF_AGENT_RUN = "ture" is not recognized/)
      end

      context 'on an upgrade with no agents' do
        before :each do
          allow(subject).to receive(:original_pe_ver).and_return('2016.4')
          # Only an install writes pe.conf; this proves the upgrade path ran.
          expect(subject).not_to receive(:setup_pe_conf)
        end

        it 'runs puppet twice on the master by default, including the services.conf run' do
          expect(subject).to receive(:on).with(mono_master, "puppet agent -t", :acceptable_exit_codes => [0, 2]).twice
          expect(subject).to receive(:step).with(/populate services\.conf/).and_call_original
          expect(subject).not_to receive(:install_agents_only_on)
          allow(subject.logger).to receive(:notify)
          expect(subject.logger).not_to receive(:notify).with(/Skipping the services\.conf/)
          subject.do_install_pe_with_pe_managed_external_postgres([mono_master, pe_postgres], {})
        end

        it 'skips the services.conf run when :pe_skip_services_conf_agent_run is set' do
          subject.options[:pe_skip_services_conf_agent_run] = true
          expect(subject).to receive(:on).with(mono_master, "puppet agent -t", :acceptable_exit_codes => [0, 2]).once
          expect(subject).not_to receive(:step).with(/populate services\.conf/)
          allow(subject.logger).to receive(:notify)
          expect(subject.logger).to receive(:notify).with(/Skipping the services\.conf puppet run on the primary \(PE-19054\)/).once
          subject.do_install_pe_with_pe_managed_external_postgres([mono_master, pe_postgres], {})
        end
      end
    end

    it 'will rescue out of the error and complete the installation' do
      allow(subject).to receive(:fetch_pe).with([mono_master, pe_postgres], {}).and_return(true)
      allow(subject).to receive(:master).and_return(mono_master)
      allow(subject).to receive(:database).and_return(mono_master)
      allow(subject).to receive(:dashboard).and_return(mono_master)
      allow(subject).to receive(:pe_postgres).and_return(pe_postgres)

      allow(subject).to receive(:original_pe_ver).and_return('2017.2')
      allow(subject).to receive(:prepare_host_installer_options).exactly(2).times
      allow(subject).to receive(:setup_pe_conf).exactly(2).times

      #installer command on master is called twice on install
      expect(subject).to receive(:execute_installer_cmd).with(mono_master, {}).and_raise(Beaker::Host::CommandFailure).once.ordered

      allow(subject).to receive(:is_expected_pe_postgres_failure?).and_return(true)
      allow(subject).to receive(:execute_installer_cmd).with(pe_postgres, {}).once
      expect(subject).to receive(:execute_installer_cmd).with(mono_master, {}).once.ordered

      allow(subject).to receive(:stop_agent_on).and_return(true)
      expect(subject).to receive(:stop_agent_on).with([mono_master, pe_postgres], :run_in_parallel => true).once

      allow(subject).to receive(:on).with(mono_master, "puppet agent -t", :acceptable_exit_codes=>[0, 2]).exactly(3).times
      allow(subject).to receive(:on).with(pe_postgres, "puppet agent -t", :acceptable_exit_codes=> [0, 2]).once

      allow(subject).to receive(:install_agents_only_on).with([agent], {})
      allow(subject).to receive(:run_puppet_on_non_infrastructure_nodes).with([agent])

      expect{ subject.do_install_pe_with_pe_managed_external_postgres([mono_master, pe_postgres, agent], {}) }.not_to raise_error
    end

    it 'says in the console that the initial master install failure was expected' do
      allow(subject).to receive(:fetch_pe).with([mono_master, pe_postgres], {}).and_return(true)
      allow(subject).to receive(:master).and_return(mono_master)
      allow(subject).to receive(:database).and_return(mono_master)
      allow(subject).to receive(:dashboard).and_return(mono_master)
      allow(subject).to receive(:pe_postgres).and_return(pe_postgres)

      allow(subject).to receive(:original_pe_ver).and_return('2017.2')
      allow(subject).to receive(:prepare_host_installer_options).exactly(2).times
      allow(subject).to receive(:setup_pe_conf).exactly(2).times

      expect(subject).to receive(:execute_installer_cmd).with(mono_master, {}).and_raise(Beaker::Host::CommandFailure, 'Host exited with 6').once.ordered
      allow(subject).to receive(:is_expected_pe_postgres_failure?).and_return(true)
      allow(subject).to receive(:execute_installer_cmd).with(pe_postgres, {}).once
      expect(subject).to receive(:execute_installer_cmd).with(mono_master, {}).once.ordered

      allow(subject).to receive(:stop_agent_on).and_return(true)
      allow(subject).to receive(:on).with(mono_master, "puppet agent -t", :acceptable_exit_codes=>[0, 2])
      allow(subject).to receive(:on).with(pe_postgres, "puppet agent -t", :acceptable_exit_codes=> [0, 2])
      allow(subject).to receive(:install_agents_only_on).with([agent], {})
      allow(subject).to receive(:run_puppet_on_non_infrastructure_nodes).with([agent])

      allow(subject.logger).to receive(:notify)
      expect(subject.logger).to receive(:notify).with(/The initial master install failed as expected \(pe-postgres is not installed yet\): Host exited with 6/).once
      expect(subject.logger).to receive(:notify).with(/Continuing: the pe-postgres node is installed next/).once

      expect{ subject.do_install_pe_with_pe_managed_external_postgres([mono_master, pe_postgres, agent], {}) }.not_to raise_error
    end

    it 'does not say the initial master install failed when it succeeded' do
      allow(subject).to receive(:fetch_pe).with([mono_master, pe_postgres], {}).and_return(true)
      allow(subject).to receive(:master).and_return(mono_master)
      allow(subject).to receive(:database).and_return(mono_master)
      allow(subject).to receive(:dashboard).and_return(mono_master)
      allow(subject).to receive(:pe_postgres).and_return(pe_postgres)

      allow(subject).to receive(:original_pe_ver).and_return('2017.2')
      allow(subject).to receive(:prepare_host_installer_options).exactly(2).times
      allow(subject).to receive(:setup_pe_conf).exactly(2).times
      allow(subject).to receive(:execute_installer_cmd)
      allow(subject).to receive(:stop_agent_on).and_return(true)
      allow(subject).to receive(:on).with(mono_master, "puppet agent -t", :acceptable_exit_codes=>[0, 2])
      allow(subject).to receive(:on).with(pe_postgres, "puppet agent -t", :acceptable_exit_codes=> [0, 2])
      allow(subject).to receive(:install_agents_only_on).with([agent], {})
      allow(subject).to receive(:run_puppet_on_non_infrastructure_nodes).with([agent])

      expect(subject.logger).not_to receive(:notify).with(/failed as expected/)
      expect{ subject.do_install_pe_with_pe_managed_external_postgres([mono_master, pe_postgres, agent], {}) }.not_to raise_error
    end

    it 'will fail install as expected if rescue does not match error message' do
      allow(subject).to receive(:fetch_pe).with([mono_master, pe_postgres], {}).and_return(true)
      allow(subject).to receive(:master).and_return(mono_master)
      allow(subject).to receive(:database).and_return(mono_master)
      allow(subject).to receive(:dashboard).and_return(mono_master)
      allow(subject).to receive(:pe_postgres).and_return(pe_postgres)

      allow(subject).to receive(:original_pe_ver).and_return('2017.2')
      allow(subject).to receive(:prepare_host_installer_options).exactly(2).times
      allow(subject).to receive(:setup_pe_conf).exactly(2).times

      expect(subject).to receive(:execute_installer_cmd).with(mono_master, {}).and_raise(Beaker::Host::CommandFailure).once.ordered
      allow(subject).to receive(:is_expected_pe_postgres_failure?).and_return(false)

      expect{ subject.do_install_pe_with_pe_managed_external_postgres([mono_master, pe_postgres, agent], {}) }.to raise_error(RuntimeError, /\AInstall on master failed in an unexpected manner: /)
    end

    it 'will do a monolithic upgrade of PE with an external postgres that is managed by PE' do
      allow(subject).to receive(:fetch_pe).with([mono_master, pe_postgres], {}).and_return(true)
      allow(subject).to receive(:master).and_return(mono_master)
      allow(subject).to receive(:database).and_return(mono_master)
      allow(subject).to receive(:dashboard).and_return(mono_master)
      allow(subject).to receive(:pe_postgres).and_return(pe_postgres)

      allow(subject).to receive(:original_pe_ver).and_return('2016.4')
      allow(subject).to receive(:prepare_host_installer_options).exactly(2).times
      allow(subject).to receive(:setup_pe_conf).exactly(2).times

      #installer command on master is only called once on upgrade
      allow(subject).to receive(:execute_installer_cmd).with(mono_master, {}).once
      allow(subject).to receive(:execute_installer_cmd).with(pe_postgres, {}).once

      allow(subject).to receive(:stop_agent_on).and_return(true)
      expect(subject).to receive(:stop_agent_on).with([mono_master, pe_postgres], :run_in_parallel => true).once


      allow(subject).to receive(:on).with(mono_master, "puppet agent -t", :acceptable_exit_codes=>[0, 2]).twice
      allow(subject).to receive(:on).with(pe_postgres, "puppet agent -t", :acceptable_exit_codes=> [0, 2]).once

      expect{ subject.do_install_pe_with_pe_managed_external_postgres([mono_master, pe_postgres], {}) }.not_to raise_error
    end

    it 'will do a split installation of PE with an external postgres that is managed by PE' do
      allow(subject).to receive(:fetch_pe).with([split_master, split_database, split_console, pe_postgres], {}).and_return(true)
      allow(subject).to receive(:master).and_return(split_master)
      allow(subject).to receive(:database).and_return(split_database)
      allow(subject).to receive(:dashboard).and_return(split_console)
      allow(subject).to receive(:pe_postgres).and_return(pe_postgres)

      allow(subject).to receive(:original_pe_ver).and_return('2017.2')
      allow(subject).to receive(:prepare_host_installer_options).exactly(4).times
      allow(subject).to receive(:setup_pe_conf).exactly(4).times

      #installer command on master is called twice on install
      allow(subject).to receive(:execute_installer_cmd).with(split_master, {}).twice
      allow(subject).to receive(:execute_installer_cmd).with(split_database, {}).once
      allow(subject).to receive(:execute_installer_cmd).with(split_console, {}).once
      allow(subject).to receive(:execute_installer_cmd).with(pe_postgres, {}).once

      allow(subject).to receive(:stop_agent_on).and_return(true)
      expect(subject).to receive(:stop_agent_on).with([split_master, split_database, split_console, pe_postgres], :run_in_parallel => true).once

      allow(subject).to receive(:on).with(split_master, "puppet agent -t", :acceptable_exit_codes=>[0, 2]).twice
      allow(subject).to receive(:on).with(split_database, "puppet agent -t", :acceptable_exit_codes=>[0, 2]).once
      allow(subject).to receive(:on).with(split_console, "puppet agent -t", :acceptable_exit_codes=>[0, 2]).once
      allow(subject).to receive(:on).with(pe_postgres, "puppet agent -t", :acceptable_exit_codes=> [0, 2]).once

      expect{ subject.do_install_pe_with_pe_managed_external_postgres([split_master, split_database, split_console, pe_postgres], {}) }.not_to raise_error
    end

    it 'will do a split upgrade of PE with an external postgres that is managed by PE' do
      allow(subject).to receive(:fetch_pe).with([split_master, split_database, split_console, pe_postgres], {}).and_return(true)
      allow(subject).to receive(:master).and_return(split_master)
      allow(subject).to receive(:database).and_return(split_database)
      allow(subject).to receive(:dashboard).and_return(split_console)
      allow(subject).to receive(:pe_postgres).and_return(pe_postgres)

      allow(subject).to receive(:original_pe_ver).and_return('2016.4')
      allow(subject).to receive(:prepare_host_installer_options).exactly(4).times
      allow(subject).to receive(:setup_pe_conf).exactly(4).times

      #installer command on master is called once on upgrade
      allow(subject).to receive(:execute_installer_cmd).with(split_master, {}).once
      allow(subject).to receive(:execute_installer_cmd).with(split_database, {}).once
      allow(subject).to receive(:execute_installer_cmd).with(split_console, {}).once
      allow(subject).to receive(:execute_installer_cmd).with(pe_postgres, {}).once

      allow(subject).to receive(:stop_agent_on).and_return(true)
      expect(subject).to receive(:stop_agent_on).with([split_master, split_database, split_console, pe_postgres], :run_in_parallel => true).once

      allow(subject).to receive(:on).with(split_master, "puppet agent -t", :acceptable_exit_codes=>[0, 2]).twice
      allow(subject).to receive(:on).with(split_database, "puppet agent -t", :acceptable_exit_codes=>[0, 2]).once
      allow(subject).to receive(:on).with(split_console, "puppet agent -t", :acceptable_exit_codes=>[0, 2]).once
      allow(subject).to receive(:on).with(pe_postgres, "puppet agent -t", :acceptable_exit_codes=> [0, 2]).once

      expect{ subject.do_install_pe_with_pe_managed_external_postgres([split_master, split_database, split_console, pe_postgres], {}) }.not_to raise_error
    end
  end

  describe 'execute_installer_cmd' do
    let(:mono_master) { make_host('mono_master', :pe_installer => 'pe_installer', :working_dir => "tmp/2014-07-01_15.27.53", :pe_ver => '2017.2', :platform => 'ubuntu-16.04-x86_64', :roles => ['master', 'database', 'dashboard']) }

    it 'will call on with the installer command on the given host' do
      allow(subject).to receive(:on).with(mono_master, "cd tmp/2014-07-01_15.27.53/ && ./pe_installer -y ")
      expect{ subject.execute_installer_cmd(mono_master, {}) }.not_to raise_error
    end
  end

  describe 'original_pe_ver' do
    let(:master) { make_host('master', :platform => 'ubuntu-16.04-x86_64', :roles => ['master', 'database', 'dashboard']) }

    it 'Returns the original pe ver when in upgrade situtaiton' do
      subject.options = {:HOSTS => { 'master' => {:pe_ver => '2016.4.0'}}, :pe_ver => '2017.2'}
      expect(subject.original_pe_ver(master)).to eq('2016.4.0')
    end

    it 'Returns the only pe ver when in non-upgrade sistuation' do
      subject.options = {:HOSTS => { 'master' => {:pe_ver => '2017.2'}}, :pe_ver => '2017.2'}
      expect(subject.original_pe_ver(master)).to eq('2017.2')
    end
  end

  describe 'upgrading_to_pe_ver' do
    let(:master) { make_host('master', :platform => 'ubuntu-16.04-x86_64', :roles => ['master', 'database', 'dashboard']) }

    it 'Returns the upgrade pe ver when in upgrade situtaiton' do
      subject.options = {:HOSTS => { 'master' => {:pe_upgrade_ver => '2017.3'}}, :pe_ver => '2017.2'}
      expect(subject.upgrading_to_pe_ver(master)).to eq('2017.3')
    end

    it 'Returns just pe ver when no pe_upgrade_ver is set ' do
      subject.options = {:HOSTS => { 'master' => {:pe_upgrade_ver => nil}}, :pe_ver => '2017.2'}
      expect(subject.upgrading_to_pe_ver(master)).to eq('2017.2')
    end
  end

  describe 'get_mco_setting' do
    let(:master) { make_host('master', :pe_ver => '2018.1.0', :platform => 'ubuntu-16.04-x86_64', :roles => ['master', 'database', 'dashboard']) }
    let(:hub) { make_host('agent', :pe_ver => '2018.1', :platform => 'el-7-x86_64', :roles => ['frictionless', 'hub', 'agent']) }
    let(:spoke) { make_host('agent', :pe_ver => '2018.1', :roles => ['frictionless', 'spoke', 'agent']) }

    it 'returns mco enabled with both hub and spoke and version is greater' do
      hosts = [master, hub, spoke]
      expect(subject.get_mco_setting(hosts)).to eq({:answers => {'pe_install::disable_mco' => false}})
    end
    it 'returns mco enabled with just hub and version is greater' do
      hosts = [master, hub]
      expect(subject.get_mco_setting(hosts)).to eq({:answers => {'pe_install::disable_mco' => false}})
    end
    it 'returns mco enabled with just spoke and version is greater' do
      hosts = [master, spoke]
      expect(subject.get_mco_setting(hosts)).to eq({:answers => {'pe_install::disable_mco' => false}})
    end
    it 'returns mco enabled for versions between 2018.1 and  2018.2' do
      master['pe_ver'] = '2018.1.1'
      hosts = [master, hub, spoke]
      expect(subject.get_mco_setting(hosts)).to eq({:answers => {'pe_install::disable_mco' => false}})
    end
    it 'does not return anything for versions >= 2018.2' do
      master['pe_ver'] = '2018.2.0'
      hosts = [master, hub, spoke]
      expect(subject.get_mco_setting(hosts)).to eq({})
    end
    it 'does not return anything for versions <  2018.1' do
      master['pe_ver'] = '2017.3.7'
      hosts = [master, hub, spoke]
      expect(subject.get_mco_setting(hosts)).to eq({})
    end
  end

  describe '#deploy_frictionless_to_master' do
    let(:master) { make_host('master', :pe_ver => '2017.2', :platform => 'ubuntu-16.04-x86_64', :roles => ['master', 'database', 'dashboard']) }
    let(:agent) { make_host('agent', :pe_ver => '2017.2', :platform => 'el-7-x86_64', :packaging_platform => 'el-7-x86_64', :roles => ['frictionless']) }
    let(:compile_master) { make_host('agent', :pe_ver => '2017.2', :roles => ['frictionless', 'compile_master']) }
    let(:pe_compiler) { make_host('agent', :pe_ver => '2019.2', :roles => ['frictionless', 'pe_compiler']) }
    let(:dispatcher) { double('dispatcher') }
    let(:node_group) { { 'classes' => {} } }

    before :each do
      allow(subject).to receive(:retry_on)

      allow(subject).to receive(:hosts).and_return([master, agent])
      allow(Scooter::HttpDispatchers::ConsoleDispatcher).to receive(:new).and_return(dispatcher)

      allow(dispatcher).to receive(:get_node_group_by_name).and_return(node_group)
      allow(dispatcher).to receive(:create_new_node_group_model) {|model| node_group.update(model)}
      allow(subject).to receive(:compile_masters).and_return([compile_master])
      allow(subject).to receive(:pe_compilers).and_return([pe_compiler])
    end

    it 'adds the right pe_repo class to the PE Master group' do
      subject.deploy_frictionless_to_master(agent)

      expect(node_group['classes']).to include('pe_repo::platform::el_7_x86_64')
    end

    it 'only adds classes once' do
      expect(dispatcher).to receive(:create_new_node_group_model).once

      subject.deploy_frictionless_to_master(agent)
      subject.deploy_frictionless_to_master(agent)

      expect(node_group['classes']).to include('pe_repo::platform::el_7_x86_64')
    end
  end

  describe 'do_install' do
    it 'chooses to do a simple monolithic install when appropriate' do
      expect(subject).to receive(:simple_monolithic_install)
      allow(subject).to receive(:determine_install_type).and_return(:simple_monolithic)

      subject.do_install([])
    end

    it 'chooses to do a simple monolithic install with preload when appropriate' do
      expect(subject).to receive(:simple_monolithic_install_with_preload)
      allow(subject).to receive(:determine_install_type).and_return(:simple_monolithic_install_with_preload)

      subject.do_install([])
    end

    context 'when the services.conf run is to be skipped' do
      # The method that do_install dispatches each listed install type to.
      let(:method_for_type) do
        {
          :simple_monolithic => 'simple_monolithic_install',
          :pe_managed_postgres => 'do_install_pe_with_pe_managed_external_postgres',
        }
      end

      {
        :generic => :generic_install,
        :simple_split => :generic_install,
        :simple_monolithic_install_with_preload => :simple_monolithic_install_with_preload,
      }.each do |type, install_method|
        it "warns that the switch has no effect for a #{type} install, and still installs" do
          subject.options[:pe_skip_services_conf_agent_run] = true
          allow(subject).to receive(:determine_install_type).and_return(type)
          expect(subject).to receive(install_method)
          allow(subject.logger).to receive(:warn)
          expect(subject.logger).to receive(:warn).with(/has no effect for install type #{type}/).once
          subject.do_install([])
        end
      end

      it 'lists exactly the install types whose methods have the services.conf run' do
        # Find which methods in pe_utils.rb contain the services.conf step, so
        # adding or removing that step elsewhere fails here until
        # SERVICES_CONF_AGENT_RUN_INSTALL_TYPES and method_for_type are both
        # updated. The "does not warn" examples check do_install's dispatch
        # matches method_for_type.
        source = File.read(File.expand_path('../../../lib/beaker-pe/install/pe_utils.rb', __dir__))
        current_method = nil
        methods_with_run = []
        source.each_line do |line|
          next if line =~ /^\s*#/
          current_method = Regexp.last_match(1) if line =~ /^\s*def (?:self\.)?([\w?!]+)/
          methods_with_run << current_method if line =~ /\bstep\b.*services\.conf.*PE-19054/
        end
        types = Beaker::DSL::InstallUtils::PEUtils::SERVICES_CONF_AGENT_RUN_INSTALL_TYPES
        expect(methods_with_run).not_to be_empty, 'the scan found no services.conf step; update its regex if the step text changed'
        # One step per method; a second copy in a listed method would go unnoticed otherwise.
        expect(methods_with_run.size).to eq(methods_with_run.uniq.size)
        expect(methods_with_run.uniq).to contain_exactly(*types.map { |type| method_for_type.fetch(type) })
      end

      Beaker::DSL::InstallUtils::PEUtils::SERVICES_CONF_AGENT_RUN_INSTALL_TYPES.each do |type|
        it "does not warn for a #{type} install, which do_install dispatches to its method" do
          subject.options[:pe_skip_services_conf_agent_run] = true
          allow(subject).to receive(:determine_install_type).and_return(type)
          allow(subject).to receive(:simple_monolithic_install)
          allow(subject).to receive(:do_install_pe_with_pe_managed_external_postgres)
          expect(subject).to receive(method_for_type.fetch(type).to_sym)
          allow(subject.logger).to receive(:warn)
          expect(subject.logger).not_to receive(:warn).with(/has no effect/)
          subject.do_install([])
        end
      end

      it 'rejects an unrecognized value before starting the install' do
        allow(ENV).to receive(:[]).with('BEAKER_PE_SKIP_SERVICES_CONF_AGENT_RUN').and_return('ture')
        allow(subject).to receive(:determine_install_type).and_return(:simple_monolithic)
        expect(subject).not_to receive(:verify_network_resources)
        expect(subject).not_to receive(:simple_monolithic_install)
        expect { subject.do_install([]) }.to raise_error(ArgumentError, /BEAKER_PE_SKIP_SERVICES_CONF_AGENT_RUN = "ture" is not recognized/)
      end

      it 'does not warn when the switch is off' do
        allow(subject).to receive(:determine_install_type).and_return(:generic)
        allow(subject).to receive(:generic_install)
        allow(subject.logger).to receive(:warn)
        expect(subject.logger).not_to receive(:warn).with(/has no effect/)
        subject.do_install([])
      end

      it 'logs nothing about the run when the switch is set to keep it on a path without the run' do
        subject.options[:pe_skip_services_conf_agent_run] = false
        allow(subject).to receive(:determine_install_type).and_return(:generic)
        allow(subject).to receive(:generic_install)
        allow(subject.logger).to receive(:warn)
        allow(subject.logger).to receive(:notify)
        expect(subject.logger).not_to receive(:warn).with(/services\.conf/)
        expect(subject.logger).not_to receive(:notify).with(/services\.conf/)
        subject.do_install([])
      end

      it 'names the env var and its value when the env var is set' do
        allow(ENV).to receive(:[]).with('BEAKER_PE_SKIP_SERVICES_CONF_AGENT_RUN').and_return('yes')
        allow(subject).to receive(:determine_install_type).and_return(:generic)
        allow(subject).to receive(:generic_install)
        allow(subject.logger).to receive(:warn)
        expect(subject.logger).to receive(:warn).with(/\ASkipping the services\.conf run was requested \(BEAKER_PE_SKIP_SERVICES_CONF_AGENT_RUN is set \("yes"\)\), but this has no effect for install type generic, which has no separate services\.conf run to skip\z/).once
        subject.do_install([])
      end

      it 'names the option and its value when the option is set' do
        subject.options[:pe_skip_services_conf_agent_run] = true
        allow(subject).to receive(:determine_install_type).and_return(:simple_split)
        allow(subject).to receive(:generic_install)
        allow(subject.logger).to receive(:warn)
        expect(subject.logger).to receive(:warn).with(/\ASkipping the services\.conf run was requested \(the :pe_skip_services_conf_agent_run option is set \(true\)\), but this has no effect for install type simple_split, which has no separate services\.conf run to skip\z/).once
        subject.do_install([])
      end
    end

    context "install rpm file in sles host" do
      let(:opts) {
        { :puppet_collection => 'puppet7' }
      }
      let(:stream) { opts[:puppet_collection] }
      let(:puppet_agent_ver) { '7.29.1.26' }
      let(:agent_downloads_url) { "http://agent-downloads.delivery.puppetlabs.net/puppet-agent" }
      let(:master_version) { '7.29.1.26.gf344eeefa' }
      let(:path) { "#{agent_downloads_url}/#{puppet_agent_ver}/repos/sles/11/#{stream}/x86_64" }
      let(:filename) { "puppet-agent-#{master_version}-1.sles11.x86_64" }
      let(:extension) { '.rpm' }
      let(:url) { "#{path}/#{filename}#{extension}" }

      it "generates the correct url to download the package" do
        allow( subject ).to receive( :puppet_fact ).and_return( master_version )
        allow( subject ).to receive( :master ).and_return( {} )

        expect( hosts[4] ).to receive( :install_package_with_rpm ).with( url ).once
        subject.install_rpm_on_sles11_host(hosts[4], puppet_agent_ver, opts)
      end
    end

    context 'install pkg.gz file in solaris host' do
      let(:opts) {
        { :puppet_collection => 'puppet8' }
      }
      let(:stream) { opts[:puppet_collection] }
      let(:puppet_agent_ver) { '8.16.0' }
      let(:agent_downloads_url) { "http://agent-downloads.delivery.puppetlabs.net/puppet-agent" }
      let(:master_version) { '8.16.0' }
      let(:path) { "#{agent_downloads_url}/#{puppet_agent_ver}/repos/solaris/10/#{stream}" }
      let(:filename) { "puppet-agent-#{master_version}-1.sparc.pkg.gz" }
      let(:url) { "#{path}/#{filename}" }
      let(:vanagon_noask) do
        <<-NOASK
# Write the noask file to a temporary directory
# please see man -s 4 admin for details about this file:
# http://www.opensolarisforum.org/man/man4/admin.html
#
# The key thing we don\'t want to prompt for are conflicting files.
# The other nocheck settings are mostly defensive to prevent prompts
# We _do_ want to check for available free space and abort if there is
# not enough
mail=
# Overwrite already installed instances
instance=overwrite
# Do not bother checking for partially installed packages
partial=nocheck
# Do not bother checking the runlevel
runlevel=nocheck
# Do not bother checking package dependencies (We take care of this)
idepend=nocheck
rdepend=nocheck
# DO check for available free space and abort if there isn\'t enough
space=quit
# Do not check for setuid files.
setuid=nocheck
# Do not check if files conflict with other packages
conflict=nocheck
# We have no action scripts.  Do not check for them.
action=nocheck
# Install to the default base directory.
basedir=default
NOASK
      end

      it 'generates the correct url to download the package' do
        allow( subject ).to receive( :puppet_fact ).and_return( master_version )
        allow( subject ).to receive( :master ).and_return( {} )

        expect( hosts[5] ).to receive( :execute ).with( "echo \"#{vanagon_noask}\" > /var/tmp/vanagon-noask" ).once
        expect( hosts[5] ).to receive( :execute ).with( "curl --output #{filename} #{url} && gunzip -c #{filename} | pkgadd -d /dev/stdin -a /var/tmp/vanagon-noask all" ).once
        subject.install_pkg_on_sol10_sparc_host(hosts[5], puppet_agent_ver, opts)
      end
    end

    context "install rpm file in el-7 host" do
      let(:opts) {
        { :puppet_collection => 'puppet9' }
      }
      let(:stream) { opts[:puppet_collection] }
      let(:puppet_agent_ver) { '9.1.1.30' }
      let(:agent_downloads_url) { "http://agent-downloads.delivery.puppetlabs.net/puppet-agent" }
      let(:master_version) { '9.1.1.30' }
      let(:path) { "#{agent_downloads_url}/#{puppet_agent_ver}/repos/el/7/#{stream}/x86_64" }
      let(:filename) { "puppet-agent-#{master_version}-1.el7.x86_64" }
      let(:extension) { '.rpm' }
      let(:url) { "#{path}/#{filename}#{extension}" }

      it "generates the correct url to download the package" do
        allow( subject ).to receive( :puppet_fact ).and_return( master_version )
        allow( subject ).to receive( :master ).and_return( {} )

        expect( el7host ).to receive( :install_package_with_rpm ).with( url ).once
        subject.install_rpm_on_el7_host(el7host, puppet_agent_ver, opts)
      end
    end

    it 'can perform a simple installation' do
      expect(subject).to receive(:get_mco_setting).and_return({}).thrice
      allow( subject ).to receive( :verify_network_resources).with(hosts, nil)
      allow( subject ).to receive( :on ).and_return( Beaker::Result.new( {}, '' ) )
      allow( subject ).to receive( :fetch_pe ).and_return( true )
      allow( subject ).to receive( :create_remote_file ).and_return( true )
      allow( subject ).to receive( :sign_certificate_for ).and_return( true )
      allow( subject ).to receive( :stop_agent_on ).and_return( true )
      allow( subject ).to receive( :sleep_until_puppetdb_started ).and_return( true )
      allow( subject ).to receive( :max_version ).with(anything, '3.8').and_return('3.0')
      allow( subject ).to receive( :puppet_agent ) do |arg|
        "puppet agent #{arg}"
      end
      allow( subject ).to receive( :puppet ) do |arg|
        "puppet #{arg}"
      end

      allow( subject ).to receive( :hosts ).and_return( hosts )
      #create answers file per-host, except windows
      expect( subject ).to receive( :create_remote_file ).with( hosts[0], /answers/, /q/ ).once
      # copy the pe.conf
      expect( subject ).to receive( :scp_from ).and_return(true)
      #run installer on all hosts
      expect( subject ).to receive( :on ).with( hosts[0], /puppet-enterprise-installer/ ).once
      expect( subject ).to receive( :install_msi_on ).with ( any_args ) do | host, msi_path, msi_opts, opts |
        expect( host ).to eq( hosts[1] )
      end.once
      expect( subject ).to receive( :on ).with( hosts[2], / hdiutil attach puppet-enterprise-3.0-osx-10.9-x86_64.dmg && installer -pkg \/Volumes\/puppet-enterprise-3.0\/puppet-enterprise-installer-3.0.pkg -target \// ).once
      expect( hosts[3] ).to receive( :install_from_file ).with( /swix$/ ).once
      #does extra mac/EOS specific commands
      expect( subject ).to receive( :on ).with( hosts[2], /puppet config set server/ ).once
      expect( subject ).to receive( :on ).with( hosts[3], /puppet config set server/ ).once
      expect( subject ).to receive( :on ).with( hosts[2], /puppet config set certname/ ).once
      expect( subject ).to receive( :on ).with( hosts[3], /puppet config set certname/ ).once
      expect( subject ).to receive( :on ).with( hosts[2], /puppet agent -t/, :acceptable_exit_codes => [1] ).once
      expect( subject ).to receive( :on ).with( hosts[3], /puppet agent -t/, :acceptable_exit_codes => [0, 1] ).once
      #sign certificate per-host
      expect( subject ).to receive( :sign_certificate_for ).with( hosts[0] ).once
      expect( subject ).to receive( :sign_certificate_for ).with( hosts[1] ).once
      expect( subject ).to receive( :sign_certificate_for ).with( hosts[2] ).once
      expect( subject ).to receive( :sign_certificate_for ).with( hosts[3] ).once
      #stop puppet agent on all hosts
      expect( subject ).to receive( :stop_agent_on ).with( hosts[0] ).once
      expect( subject ).to receive( :stop_agent_on ).with( hosts[1] ).once
      expect( subject ).to receive( :stop_agent_on ).with( hosts[2] ).once
      expect( subject ).to receive( :stop_agent_on ).with( hosts[3] ).once
      # We wait for puppetdb to restart 3 times; once before the first puppet run, and then during each puppet run
      expect( subject ).to receive( :sleep_until_puppetdb_started ).with( hosts[0] ).exactly(3).times
      #run each puppet agent (also captures the final run below)
      expect( subject ).to receive( :on ).with( hosts[0], /puppet agent -t/, :acceptable_exit_codes => [0,2] ).twice
      expect( subject ).to receive( :on ).with( hosts[1], /puppet agent -t/, :acceptable_exit_codes => [0,2] ).twice
      expect( subject ).to receive( :on ).with( hosts[2], /puppet agent -t/, :acceptable_exit_codes => [0,2] ).twice
      expect( subject ).to receive( :on ).with( hosts[3], /puppet agent -t/, :acceptable_exit_codes => [0,2] ).twice
      #run rake task on dashboard

      expect( subject ).to receive( :on ).with( hosts[0], /\/opt\/puppet\/bin\/rake -sf \/opt\/puppet\/share\/puppet-dashboard\/Rakefile .* RAILS_ENV=production/ ).once
      #wait for all hosts to appear in the dashboard
      #run puppet agent now that installation is complete
      # This is captured above (run each puppet agent)

      hosts.each do |host|
        allow( host ).to receive( :tmpdir )
        allow( subject ).to receive( :configure_type_defaults_on ).with( host )
      end

      subject.do_install( hosts, opts )
    end

    it 'can perform a masterless installation' do
      hosts = make_hosts({
        :pe_ver => '3.0',
        :roles => ['agent']
      }, 1)
      opts[:masterless] = true
      expect(subject).to receive(:get_mco_setting).and_return({})

      allow( subject ).to receive( :verify_network_resources).with(hosts, nil)
      allow( subject ).to receive( :hosts ).and_return( hosts )
      allow( subject ).to receive( :on ).and_return( Beaker::Result.new( {}, '' ) )
      allow( subject ).to receive( :fetch_pe ).and_return( true )
      allow( subject ).to receive( :create_remote_file ).and_return( true )
      allow( subject ).to receive( :stop_agent_on ).and_return( true )
      allow( subject ).to receive( :max_version ).with(['3.0'], '3.8').and_return('3.0')

      expect( subject ).to receive( :on ).with( hosts[0], /puppet-enterprise-installer/ ).once
      expect( subject ).to receive( :create_remote_file ).with( hosts[0], /answers/, /q/ ).once
      expect( subject ).to_not receive( :sign_certificate_for )
      expect( subject ).to receive( :stop_agent_on ).with( hosts[0] ).once
      expect( subject ).to_not receive( :sleep_until_puppetdb_started )
      expect( subject ).to_not receive( :on ).with( hosts[0], /puppet agent -t/, :acceptable_exit_codes => [0,2] )

      hosts.each do |host|
        allow( host ).to receive( :tmpdir )
        allow( subject ).to receive( :configure_type_defaults_on ).with( host )
      end

      subject.do_install( hosts, opts)
    end

    it 'can perform a 4+ installation using AIO agents' do
      hosts = make_hosts({
        :pe_ver => '4.0',
        :roles => ['agent'],
      }, 4)
      hosts[0][:roles] = ['master', 'database', 'dashboard']
      hosts[1][:platform] = 'windows'
      hosts[2][:platform] = Beaker::Platform.new('el-6-x86_64')
      hosts[2][:pe_promoted_builds_url] = nil
      hosts[3][:pe_promoted_builds_url] = 'test-url'

      allow( subject ).to receive( :verify_network_resources).with(hosts, nil)
      allow( subject ).to receive( :hosts ).and_return( hosts )
      allow( subject ).to receive( :options ).and_return(Beaker::Options::Presets.new.presets)
      allow( subject ).to receive( :on ).and_return( Beaker::Result.new( {}, '' ) )
      allow( subject ).to receive( :fetch_pe ).and_return( true )
      allow( subject ).to receive( :create_remote_file ).and_return( true )
      allow( subject ).to receive( :sign_certificate_for ).and_return( true )
      allow( subject ).to receive( :stop_agent_on ).and_return( true )
      allow( subject ).to receive( :sleep_until_puppetdb_started ).and_return( true )
      allow( subject ).to receive( :max_version ).with(anything, '3.8').and_return('4.0')
      allow( subject ).to receive( :puppet_agent ) do |arg|
        "puppet agent #{arg}"
      end
      allow( subject ).to receive( :puppet ) do |arg|
        "puppet #{arg}"
      end

      pa_version = 'rarified_air_9364'
      allow( subject ).to receive( :get_puppet_agent_version ).and_return( pa_version )

      allow( subject ).to receive( :hosts ).and_return( hosts )
      #create answers file per-host, except windows
      expect( subject ).to receive( :create_remote_file ).with( hosts[0], /answers/, /q/ ).once
      #run installer on all hosts
      expect( subject ).to receive( :on ).with( hosts[0], /puppet-enterprise-installer/ ).once
      expect( subject ).to receive( :install_puppet_agent_pe_promoted_repo_on ).with(
        hosts[1],
        {
          :puppet_agent_version   => pa_version,
          :puppet_agent_sha       => nil,
          :pe_ver                 => hosts[1][:pe_ver],
          :puppet_collection      => nil,
        }
      ).once
      expect( subject ).to receive( :install_puppet_agent_pe_promoted_repo_on ).with(
        hosts[2],
        {
          :puppet_agent_version   => pa_version,
          :puppet_agent_sha       => nil,
          :pe_ver                 => hosts[2][:pe_ver],
          :puppet_collection      => nil,
        }
      ).once
      expect( subject ).to receive( :install_puppet_agent_pe_promoted_repo_on ).with(
        hosts[3],
        {
          :puppet_agent_version   => pa_version,
          :puppet_agent_sha       => nil,
          :pe_ver                 => hosts[3][:pe_ver],
          :puppet_collection      => nil,
          :pe_promoted_builds_url => 'test-url'
        }
      ).once
      hosts.each do |host|
        expect( subject ).to receive( :configure_type_defaults_on ).with( host ).once
        expect( subject ).to receive( :sign_certificate_for ).with( host ).once
        expect( subject ).to receive( :stop_agent_on ).with( host ).once
        # Each puppet agent runs twice, once for the initial run, and once to configure mcollective
        expect( subject ).to receive( :on ).with( host, /puppet agent -t/, :acceptable_exit_codes => [0,2] ).twice
      end
      # We wait for puppetdb to restart 3 times; once before the first puppet run, and then during each puppet run
      expect( subject ).to receive( :sleep_until_puppetdb_started ).with( hosts[0] ).exactly(3).times
      #wait for all hosts to appear in the dashboard
      #run puppet agent now that installation is complete
      # tested above in the hosts loop ^^

      hosts.each do |host|
        allow( host ).to receive( :tmpdir )
        allow( subject ).to receive( :configure_type_defaults_on ).with( host )
      end

      expect( subject ).to receive( :scp_from ).and_return(true)
      subject.do_install( hosts, opts )
    end

    it 'can perform a 4/3 mixed installation with AIO and -non agents' do
      hosts = make_hosts({
                           :pe_ver => '4.0',
                           :roles => ['agent'],
                         }, 3)
      hosts[0][:roles] = ['master', 'database', 'dashboard']
      hosts[1][:platform] = 'windows'
      hosts[2][:platform] = Beaker::Platform.new('el-6-x86_64')
      hosts[2][:pe_ver]   = '3.8'

      allow( subject ).to receive( :verify_network_resources).with(hosts, nil)
      pa_version = 'rarified_air_1675'
      allow( subject ).to receive( :get_puppet_agent_version ).and_return( pa_version )

      allow( subject ).to receive( :hosts ).and_return( hosts )
      allow( subject ).to receive( :options ).and_return(Beaker::Options::Presets.new.presets)
      allow( subject ).to receive( :on ).and_return( Beaker::Result.new( {}, '' ) )
      allow( subject ).to receive( :fetch_pe ).and_return( true )
      allow( subject ).to receive( :create_remote_file ).and_return( true )
      allow( subject ).to receive( :sign_certificate_for ).and_return( true )
      allow( subject ).to receive( :stop_agent_on ).and_return( true )
      allow( subject ).to receive( :sleep_until_puppetdb_started ).and_return( true )
      allow( subject ).to receive( :max_version ).with(anything, '3.8').and_return('4.0')
      allow( subject ).to receive( :puppet_agent ) do |arg|
        "puppet agent #{arg}"
      end
      allow( subject ).to receive( :puppet ) do |arg|
        "puppet #{arg}"
      end

      allow( subject ).to receive( :hosts ).and_return( hosts )
      #create answers file per-host, except windows
      expect( subject ).to receive( :create_remote_file ).with( hosts[0], /answers/, /q/ ).once
      #run installer on all hosts
      expect( subject ).to receive( :on ).with( hosts[0], /puppet-enterprise-installer/ ).once
      expect( subject ).to receive( :install_puppet_agent_pe_promoted_repo_on ).with(
        hosts[1],
        {
          :puppet_agent_version => pa_version,
          :puppet_agent_sha => nil,
          :pe_ver => hosts[1][:pe_ver],
          :puppet_collection => nil,
        }
      ).once
      expect( subject ).to receive( :on ).with( hosts[2], /puppet-enterprise-installer/ ).once
      hosts.each do |host|
        expect( subject ).to receive( :configure_type_defaults_on ).with( host ).once
        expect( subject ).to receive( :sign_certificate_for ).with( host ).once
        expect( subject ).to receive( :stop_agent_on ).with( host ).once
        # Each puppet agent runs twice, once for the initial run, and once to configure mcollective
        expect( subject ).to receive( :on ).with( host, /puppet agent -t/, :acceptable_exit_codes => [0,2] ).twice
      end
      #  We wait for puppetdb to restart 3 times; once before the first puppet run, and then during each puppet run
      expect( subject ).to receive( :sleep_until_puppetdb_started ).with( hosts[0] ).exactly(3).times
      #wait for all hosts to appear in the dashboard
      #run puppet agent now that installation is complete
      # tested above in the hosts loop ^^

      hosts.each do |host|
        allow( host ).to receive( :tmpdir )
        allow( subject ).to receive( :configure_type_defaults_on ).with( host )
      end

      expect( subject ).to receive( :scp_from ).and_return(true)
      subject.do_install( hosts, opts )
    end

    it 'sets puppet-agent acceptable_exit_codes correctly for config helper on upgrade' do
      hosts = make_hosts({
        :previous_pe_ver => '3.0',
        :pe_ver => '4.0',
        :pe_upgrade_ver => '4.0',
        :roles => ['agent'],
      }, 2)
      hosts[0][:roles] = ['master', 'database', 'dashboard']
      hosts[1][:platform] = Beaker::Platform.new('el-6-x86_64')
      opts[:HOSTS] = {}
      expect(subject).to receive(:get_mco_setting).and_return({})
      hosts.each do |host|
        opts[:HOSTS][host.name] = host
      end

      allow( subject ).to receive( :verify_network_resources).with(hosts, nil)
      pa_version = 'rarified_air_75699'
      allow( subject ).to receive( :get_puppet_agent_version ).and_return( pa_version )

      allow( subject ).to receive( :hosts ).and_return( hosts )
      allow( subject ).to receive( :options ).and_return(Beaker::Options::Presets.new.presets)
      allow( subject ).to receive( :on ).and_return( Beaker::Result.new( {}, '' ) )
      allow( subject ).to receive( :fetch_pe ).and_return( true )
      allow( subject ).to receive( :create_remote_file ).and_return( true )
      allow( subject ).to receive( :sign_certificate_for ).and_return( true )
      allow( subject ).to receive( :stop_agent_on ).and_return( true )
      allow( subject ).to receive( :sleep_until_puppetdb_started ).and_return( true )
      allow( subject ).to receive( :max_version ).with(anything, '3.8').and_return('4.0')
      allow( subject ).to receive( :puppet_agent ) do |arg|
        "puppet agent #{arg}"
      end
      allow( subject ).to receive( :puppet ) do |arg|
        "puppet #{arg}"
      end

      allow( subject ).to receive( :hosts ).and_return( hosts )
      #create answers file per-host, except windows
      allow( subject ).to receive( :create_remote_file ).with( hosts[0], /answers/, /q/ )
      #run installer on all hosts
      allow( subject ).to receive( :on ).with( hosts[0], /puppet-enterprise-installer/ )
      allow( subject ).to receive(
        :install_puppet_agent_pe_promoted_repo_on
      ).with( hosts[1], {
        :puppet_agent_version   => pa_version,
        :puppet_agent_sha       => nil,
        :pe_ver                 => hosts[1][:pe_ver],
        :puppet_collection      => nil,
      } )
      # expect( subject ).to receive( :on ).with( hosts[2], /puppet-enterprise-installer/ ).once
      hosts.each do |host|
        allow( subject ).to receive( :add_pe_defaults_on ).with( host ) unless subject.aio_version?(host)
        allow( subject ).to receive( :sign_certificate_for ).with( host )
        allow( subject ).to receive( :stop_agent_on ).with( host )
        # Each puppet agent runs twice, once for the initial run, and once to configure mcollective
        allow( subject ).to receive( :on ).with( host, /puppet agent -t/, :acceptable_exit_codes => [0,2] )
      end
      #  We wait for puppetdb to restart 3 times; once before the first puppet run, and then during each puppet run
      allow( subject ).to receive( :sleep_until_puppetdb_started ).with( hosts[0] ).exactly(3).times
      #run puppet agent now that installation is complete
      allow( subject ).to receive( :on ).with( hosts, /puppet agent/, :acceptable_exit_codes => [0,2] ).twice

      opts[:type] = :upgrade
      expect( subject ).to receive( :setup_defaults_and_config_helper_on ).with( hosts[1], hosts[0], [0, 1, 2] )

      hosts.each do |host|
        allow( host ).to receive( :tmpdir )
        allow( subject ).to receive( :configure_type_defaults_on ).with( host )
      end

      expect( subject ).to receive( :scp_from ).and_return(true)
      subject.do_install( hosts, opts )
    end

  end

  describe 'simple_monolithic_install' do
    let(:monolithic) { make_host('monolithic', :pe_ver => '2016.4', :platform => 'el-7-x86_64', :packaging_platform => 'el-7-x86_64', :roles => [ 'master', 'database', 'dashboard' ]) }
    let(:el_agent) { make_host('agent', :pe_ver => '2016.4', :platform => 'el-7-x86_64', :packaging_platform => 'el-7-86_64', :roles => ['frictionless']) }
    let(:deb_agent) { make_host('agent', :pe_ver => '2016.4', :platform => 'debian-7-x86_64', :packaging_platform => 'debian-7-x86_64', :roles => ['frictionless']) }

    before :each do
      allow(subject).to receive(:on)
      allow(subject).to receive(:configure_type_defaults_on)
      allow(subject).to receive(:prepare_hosts)
      allow(subject).to receive(:fetch_pe)
      allow(subject).to receive(:prepare_host_installer_options)
      allow(subject).to receive(:generate_installer_conf_file_for)
      allow(subject).to receive(:deploy_frictionless_to_master)
      allow(subject).to receive(:install_agents_only_on)
      allow(subject).to receive(:waitforlock_flag).and_return('')

      allow(subject).to receive(:installer_cmd).with(monolithic, anything()).and_return("install master")
      allow(subject).to receive(:installer_cmd).with(el_agent, anything()).and_return("install el agent")
      allow(subject).to receive(:installer_cmd).with(deb_agent, anything()).and_return("install deb agent")

      allow(subject).to receive(:stop_agent_on)
      allow(subject).to receive(:sign_certificate_for)
    end

    it 'installs on the master then on the agents' do
      expect(subject).to receive(:on).with(monolithic, "install master").ordered
      expect(subject).to receive(:install_agents_only_on).with([el_agent, el_agent], {}).ordered
      subject.simple_monolithic_install(monolithic, [el_agent, el_agent])
    end

    it "calls prepare_hosts on all hosts instead of just master" do
      expect(subject).to receive(:prepare_hosts).with([monolithic] + [el_agent, el_agent, el_agent], {})
      subject.simple_monolithic_install(monolithic, [el_agent, el_agent, el_agent])
    end

    context 'puppet runs on the master after install' do
      before :each do
        allow(subject).to receive(:puppet_agent) { |arg| "puppet agent #{arg.strip}" }
        allow(subject).to receive(:step).and_call_original
      end

      it 'runs puppet twice on the master by default, including the services.conf run' do
        expect(subject).to receive(:on).with(monolithic, 'puppet agent -t', :acceptable_exit_codes => [0, 2]).twice
        expect(subject).to receive(:install_agents_only_on).with([el_agent], {}).ordered
        expect(subject).to receive(:step).with(/populate services\.conf/).ordered.and_call_original
        allow(subject.logger).to receive(:notify)
        expect(subject.logger).not_to receive(:notify).with(/(Skipping|Keeping) the services\.conf/)
        subject.simple_monolithic_install(monolithic, [el_agent])
      end

      it 'logs which setting kept the services.conf run when the option is false' do
        subject.options[:pe_skip_services_conf_agent_run] = false
        expect(subject).to receive(:on).with(monolithic, 'puppet agent -t', :acceptable_exit_codes => [0, 2]).twice
        expect(subject).to receive(:step).with(/populate services\.conf/).and_call_original
        allow(subject.logger).to receive(:notify)
        expect(subject.logger).to receive(:notify).with(/\AKeeping the services\.conf puppet run on the primary \(PE-19054\) because the :pe_skip_services_conf_agent_run option is set \(false\)\.\z/).once
        subject.simple_monolithic_install(monolithic, [el_agent])
      end

      it 'rejects an unrecognized value before any host work when called directly' do
        subject.options[:pe_skip_services_conf_agent_run] = 'ture'
        expect(subject).not_to receive(:configure_type_defaults_on)
        expect(subject).not_to receive(:prepare_hosts)
        expect(subject).not_to receive(:on)
        expect { subject.simple_monolithic_install(monolithic, [el_agent]) }.to raise_error(ArgumentError, /:pe_skip_services_conf_agent_run option = "ture" is not recognized/)
      end

      it 'skips only the services.conf run when pe_skip_services_conf_agent_run is set' do
        subject.options[:pe_skip_services_conf_agent_run] = true
        expect(subject).to receive(:on).with(monolithic, 'puppet agent -t', :acceptable_exit_codes => [0, 2]).once
        expect(subject).to receive(:install_agents_only_on).with([el_agent], {})
        expect(subject).to receive(:step).with(/setup mcollective and pxp-agent/).and_call_original
        expect(subject).not_to receive(:step).with(/populate services\.conf/)
        allow(subject.logger).to receive(:notify)
        expect(subject.logger).to receive(:notify).with(/Skipping the services\.conf puppet run on the primary \(PE-19054\) because the :pe_skip_services_conf_agent_run option is set/).once
        subject.simple_monolithic_install(monolithic, [el_agent])
      end
    end
  end

  describe 'install_agents_only_on' do
    let(:monolithic) { make_host('monolithic',
                                 :pe_ver => '2016.4',
                                 :platform => 'el-7-x86_64',
                                 :packaging_platform => 'el-7-x86_64',
                                 :roles => ['master', 'database', 'dashboard']) }
    let(:agent) { make_host('agent',
                            :pe_ver => '2016.4',
                            :platform => 'el-7-x86_64',
                            :packaging_platform => 'el-7-x86_64',
                            :roles => ['frictionless']) }
    before :each do
      allow(subject).to receive(:on)
      allow(subject).to receive(:hosts).and_return([monolithic, agent, agent])
      allow(subject).to receive(:configure_type_defaults_on)
      allow(subject).to receive(:deploy_frictionless_to_master)
      allow(subject).to receive(:stop_agent_on)
      allow(subject).to receive(:sign_certificate_for)
      allow(subject).to receive(:installer_cmd).with(agent, anything()).and_return("install agent")
    end

    it 'does not call deploy_frictionless_to_master if agent platform is same as master' do
      expect(subject).not_to receive(:deploy_frictionless_to_master)
      subject.install_agents_only_on([agent], opts)
    end

    it 'calls deploy_frictionless_to_master if agent platform is different from master' do
      agent['platform'] = 'deb-7-x86_64'
      agent['packaging_platform'] = 'deb-7-x86_64'
      expect(subject).to receive(:deploy_frictionless_to_master)
      subject.install_agents_only_on([agent], opts)
    end

    it 'installs agent on agent hosts' do
      agents = [agent, agent]
      expect(subject).to receive(:block_on).with(agents, { run_in_parallel: true }).twice
      subject.install_agents_only_on(agents, opts)
    end

    it 'signs certificate and stops agent on agent host' do
      agents = [agent, agent]
      expect(subject).to receive(:sign_certificate_for).with(agents)
      expect(subject).to receive(:stop_agent_on).with(agents, :run_in_parallel => true)
      subject.install_agents_only_on(agents, opts)
    end
  end

  describe 'do_higgs_install' do

    before :each do
      my_time = double( "time double" )
      allow( my_time ).to receive( :strftime ).and_return( "2014-07-01_15.27.53" )
      allow( Time ).to receive( :new ).and_return( my_time )

      hosts[0]['working_dir'] = "tmp/2014-07-01_15.27.53"
      hosts[0]['dist'] = 'dist'
      hosts[0]['pe_installer'] = 'pe-installer'
      allow( hosts[0] ).to receive( :tmpdir ).and_return( "/tmp/2014-07-01_15.27.53" )

      @fail_result = Beaker::Result.new( {}, '' )
      @fail_result.stdout = "No match here"
      @success_result = Beaker::Result.new( {}, '' )
      @success_result.stdout = "Please go to https://website in your browser to continue installation"
    end

    it 'can perform a simple installation' do
      allow( subject ).to receive( :fetch_pe ).and_return( true )
      allow( subject ).to receive( :sleep ).and_return( true )

      allow( subject ).to receive( :hosts ).and_return( hosts )

      #run higgs installer command
      expect( subject ).to receive( :on ).with( hosts[0],
                                         "cd /tmp/2014-07-01_15.27.53/puppet-enterprise-3.0-linux ; nohup ./pe-installer <<<Y > higgs_2014-07-01_15.27.53.log 2>&1 &",
                                        opts ).once
      #check to see if the higgs installation has proceeded correctly, works on second check
      expect( subject ).to receive( :on ).with( hosts[0], /cat #{hosts[0]['higgs_file']}/, { :accept_all_exit_codes => true }).and_return( @fail_result, @success_result )
      subject.do_higgs_install( hosts[0], opts )
    end

    it 'fails out after checking installation log 10 times' do
      allow( subject ).to receive( :fetch_pe ).and_return( true )
      allow( subject ).to receive( :sleep ).and_return( true )

      allow( subject ).to receive( :hosts ).and_return( hosts )

      #run higgs installer command
      expect( subject ).to receive( :on ).with( hosts[0],
                                         "cd /tmp/2014-07-01_15.27.53/puppet-enterprise-3.0-linux ; nohup ./pe-installer <<<Y > higgs_2014-07-01_15.27.53.log 2>&1 &",
                                        opts ).once
      #check to see if the higgs installation has proceeded correctly, works on second check
      expect( subject ).to receive( :on ).with( hosts[0], /cat #{hosts[0]['higgs_file']}/, { :accept_all_exit_codes => true }).exactly(10).times.and_return( @fail_result )
      expect{ subject.do_higgs_install( hosts[0], opts ) }.to raise_error RuntimeError, "Failed to kick off PE (Higgs) web installation"
    end

  end

  describe 'install_pe' do

    it 'calls do_install with sorted hosts' do
      allow( subject ).to receive( :options ).and_return( {} )
      allow( subject ).to receive( :hosts ).and_return( hosts_sorted )
      allow( subject ).to receive( :do_install ).and_return( true )
      expect( subject ).to receive( :do_install ).with( hosts, {} )
      subject.install_pe
    end

    it 'fills in missing pe_ver' do
      hosts.each do |h|
        h['pe_ver'] = nil
      end
      allow( Beaker::Options::PEVersionScraper ).to receive( :load_pe_version ).and_return( '2.8' )
      allow( subject ).to receive( :hosts ).and_return( hosts_sorted )
      allow( subject ).to receive( :options ).and_return( {} )
      allow( subject ).to receive( :do_install ).and_return( true )
      expect( subject ).to receive( :do_install ).with( hosts, {} )
      subject.install_pe
      hosts.each do |h|
        expect( h['pe_ver'] ).to be === '2.8'
      end
    end

    it 'can act upon a single host' do
      allow( subject ).to receive( :hosts ).and_return( hosts )
      allow( subject ).to receive( :sorted_hosts ).and_return( [hosts[0]] )
      expect( subject ).to receive( :do_install ).with( [hosts[0]], {} )
      subject.install_pe_on(hosts[0], {})
    end
  end

  describe 'install_higgs' do
    it 'fills in missing pe_ver' do
      hosts[0]['pe_ver'] = nil
      allow( Beaker::Options::PEVersionScraper ).to receive( :load_pe_version ).and_return( '2.8' )
      allow( subject ).to receive( :hosts ).and_return( [ hosts[1], hosts[0], hosts[2] ] )
      allow( subject ).to receive( :options ).and_return( {} )
      allow( subject ).to receive( :do_higgs_install ).and_return( true )
      expect( subject ).to receive( :do_higgs_install ).with( hosts[0], {} )
      subject.install_higgs
      expect( hosts[0]['pe_ver'] ).to be === '2.8'
    end

  end

  describe 'upgrade_pe' do

    it 'calls puppet-enterprise-upgrader for pre 3.0 upgrades' do
      allow( Beaker::Options::PEVersionScraper ).to receive( :load_pe_version ).and_return( '2.8' )
      allow( Beaker::Options::PEVersionScraper ).to receive( :load_pe_version_win ).and_return( '2.8' )
      the_hosts = [ hosts[0].dup, hosts[1].dup, hosts[2].dup ]
      allow( subject ).to receive( :hosts ).and_return( the_hosts )
      allow( subject ).to receive( :options ).and_return( {} )
      path = "/path/to/upgradepkg"
      expect( subject ).to receive( :do_install ).with( the_hosts, {:type=>:upgrade, :set_console_password=>true} )
      subject.upgrade_pe( path )
      the_hosts.each do |h|
        expect( h['pe_installer'] ).to be === 'puppet-enterprise-upgrader'
      end
    end

    it 'uses standard upgrader for post 3.0 upgrades' do
      allow( Beaker::Options::PEVersionScraper ).to receive( :load_pe_version ).and_return( '3.1' )
      allow( Beaker::Options::PEVersionScraper ).to receive( :load_pe_version_win ).and_return( '3.1' )
      the_hosts = [ hosts[0].dup, hosts[1].dup, hosts[2].dup ]
      allow( subject ).to receive( :hosts ).and_return( the_hosts )
      allow( subject ).to receive( :options ).and_return( {} )
      path = "/path/to/upgradepkg"
      expect( subject ).to receive( :do_install ).with( the_hosts, {:type=>:upgrade, :set_console_password=>true} )
      subject.upgrade_pe( path )
      the_hosts.each do |h|
        expect( h['pe_installer'] ).to be nil
      end
    end

    it 'updates pe_ver post upgrade' do
      allow( Beaker::Options::PEVersionScraper ).to receive( :load_pe_version ).and_return( '2.8' )
      allow( Beaker::Options::PEVersionScraper ).to receive( :load_pe_version_win ).and_return( '2.8' )
      the_hosts = [ hosts[0].dup, hosts[1].dup, hosts[2].dup ]
      allow( subject ).to receive( :hosts ).and_return( the_hosts )
      allow( subject ).to receive( :options ).and_return( {} )
      path = "/path/to/upgradepkg"
      expect( subject ).to receive( :do_install ).with( the_hosts, {:type=>:upgrade, :set_console_password=>true} )
      subject.upgrade_pe( path )
      the_hosts.each do |h|
        expect( h['pe_ver'] ).to be === '2.8'
      end
    end

    it 'can act upon a single host' do
      allow( Beaker::Options::PEVersionScraper ).to receive( :load_pe_version ).and_return( '3.1' )
      allow( Beaker::Options::PEVersionScraper ).to receive( :load_pe_version_win ).and_return( '3.1' )
      allow( subject ).to receive( :hosts ).and_return( hosts )
      allow( subject ).to receive( :sorted_hosts ).and_return( [hosts[0]] )
      path = "/path/to/upgradepkg"
      expect( subject ).to receive( :do_install ).with( [hosts[0]], {:type=>:upgrade, :set_console_password=>true} )
      subject.upgrade_pe_on(hosts[0], {}, path)
    end

    it 'sets previous_pe_ver' do
      subject.hosts = hosts
      host = hosts[0]
      host['pe_ver'] = '3.8.5'
      host['pe_upgrade_ver'] = '2016.2.0'
      expect(subject).to receive(:do_install).with([host], Hash)
      subject.upgrade_pe_on([host], {})
      expect(host['pe_ver']).to eq('2016.2.0')
      expect(host['previous_pe_ver']).to eq('3.8.5')
    end
  end

  describe 'fetch_and_push_pe' do

    it 'fetches the file' do
      allow( subject ).to receive( :scp_to )

      path = 'abcde/fg/hij'
      filename = 'pants'
      extension = '.txt'
      expect( subject ).to receive( :fetch_http_file ).with( path, "#{filename}#{extension}", 'tmp/pe' )
      subject.fetch_and_push_pe(unixhost, path, filename, extension)
    end

    it 'allows you to set the local copy dir' do
      allow( subject ).to receive( :scp_to )

      path = 'defg/hi/j'
      filename = 'pants'
      extension = '.txt'
      local_dir = '/root/domes'
      expect( subject ).to receive( :fetch_http_file ).with( path, "#{filename}#{extension}", local_dir )
      subject.fetch_and_push_pe(unixhost, path, filename, extension, local_dir)
    end

    it 'scp\'s to the host' do
      allow( subject ).to receive( :fetch_http_file )

      path = 'abcde/fg/hij'
      filename = 'pants'
      extension = '.txt'
      expect( subject ).to receive( :scp_to ).with( unixhost, "tmp/pe/#{filename}#{extension}", unixhost['working_dir'] )
      subject.fetch_and_push_pe(unixhost, path, filename, extension)
    end

  end

  describe 'create_agent_specified_arrays' do
    let(:master)        { make_host( 'master',       { :platform => 'linux',
                                                       :pe_ver   => '4.0',
                                                       :roles => ['master', 'agent']})}
    let(:db)            { make_host( 'db',           { :platform => 'linux',
                                                       :pe_ver   => '4.0',
                                                       :roles => ['database', 'agent']})}
    let(:console)       { make_host( 'console',      { :platform => 'linux',
                                                       :pe_ver   => '4.0',
                                                       :roles => ['dashboard', 'agent']})}
    let(:monolith)      { make_host( 'monolith',     { :platform => 'linux',
                                                       :pe_ver   => '4.0',
                                                       :roles => %w(master dashboard database)})}
    let(:frictionless)  { make_host( 'frictionless', { :platform => 'linux',
                                                       :pe_ver   => '4.0',
                                                       :roles => ['agent', 'frictionless']})}
    let(:agent1)        { make_host( 'agent1',       { :platform => 'linux',
                                                       :pe_ver   => '4.0',
                                                       :roles => ['agent']})}
    let(:agent2)        { make_host( 'agent2',       { :platform => 'linux',
                                                       :pe_ver   => '4.0',
                                                       :roles => ['agent']})}
    let(:default_agent) { make_host( 'default',      { :platform => 'linux',
                                                       :pe_ver   => '4.0',
                                                       :roles => ['default', 'agent']})}
    let(:masterless)    { make_host( 'masterless',   { :platform => 'linux',
                                                       :pe_ver   => '4.0',
                                                       :roles => ['agent', 'masterless']})}
    let(:compiler)      { make_host( 'compiler',     { :platform => 'linux',
                                                       :pe_ver   => '4.0',
                                                       :roles => ['agent', 'compile_master']})}
    let(:pe_compiler)   { make_host( 'pe_compiler',  { :platform => 'linux',
                                                       :pe_ver   => '4.0',
                                                       :roles => ['agent', 'pe_compiler']})}

    it 'sorts hosts with common PE roles' do
      these_hosts = [master, db, console, agent1, frictionless]
      agent_only, non_agent = subject.create_agent_specified_arrays(these_hosts)
      expect(agent_only.length).to be 1
      expect(agent_only).to include(agent1)
      expect(non_agent.length).to be 4
      expect(non_agent).to include(master)
      expect(non_agent).to include(db)
      expect(non_agent).to include(console)
      expect(non_agent).to include(frictionless)
    end

    # Possibly needed for NetDev and Scale testing
    it 'defaults to classifying custom roles as "agent only"' do
      these_hosts = [monolith, compiler, pe_compiler, agent1, agent2]
      agent_only, non_agent = subject.create_agent_specified_arrays(these_hosts)
      expect(agent_only.length).to be 4
      expect(agent_only).to include(agent1)
      expect(agent_only).to include(agent2)
      expect(agent_only).to include(compiler)
      expect(agent_only).to include(pe_compiler)
      expect(non_agent.length).to be 1
      expect(non_agent).to include(monolith)
    end

    # Most common form of module testing
    it 'allows a puppet-agent host to be the default test target' do
      these_hosts = [monolith, default_agent]
      agent_only, non_agent = subject.create_agent_specified_arrays(these_hosts)
      expect(agent_only.length).to be 1
      expect(agent_only).to include(default_agent)
      expect(non_agent.length).to be 1
      expect(non_agent).to include(monolith)
    end

    # Preferred module on commit scenario
    it 'handles masterless scenarios' do
      these_hosts = [masterless]
      agent_only, non_agent = subject.create_agent_specified_arrays(these_hosts)
      expect(agent_only.length).to be 1
      expect(non_agent).to be_empty
    end

    # IIRC, this is the basic PE integration smoke test
    it 'handles agent-only-less scenarios' do
      these_hosts = [monolith, frictionless]
      agent_only, non_agent = subject.create_agent_specified_arrays(these_hosts)
      expect(agent_only).to be_empty
      expect(non_agent.length).to be 2
    end
  end

  describe '#check_console_status_endpoint' do

    it 'does not do anything if version is less than 2015.2.0' do
      allow(subject).to receive(:version_is_less).and_return(true)

      global_options = subject.instance_variable_get(:@options)
      expect(global_options).not_to receive(:[]).with(:pe_console_status_attempts)
      subject.check_console_status_endpoint({})
    end

    it 'allows the number of attempts to be configured via the global options' do
      attempts = 37819
      options = {:pe_console_status_attempts => attempts}
      allow(subject).to receive(:options).and_return(options)
      allow(subject).to receive(:version_is_less).and_return(false)
      allow(subject).to receive(:fail_test)

      expect(subject).to receive(:repeat_fibonacci_style_for).with(attempts)
      subject.check_console_status_endpoint({})
    end

    it 'add query param to curling url if version is 2016.1.1' do
      unixhost[:pe_ver] = '2016.1.1'
      allow(subject).to receive(:options).and_return({})
      allow(subject).to receive(:version_is_less).and_return(false)
      json_hash = '{ "classifier-service": { "state": "running" }, "rbac-service": { "state": "running" }, "activity-service":  { "state": "running" } }'
      result = double(Beaker::Result, :stdout => "#{json_hash}")
      expect(subject).to receive(:on).with( anything, /services\?level=critical/, anything).and_return(result)
      subject.check_console_status_endpoint(unixhost)
    end

    it 'yields false to repeat_fibonacci_style_for when conditions are not true' do
      allow(subject).to receive(:options).and_return({})
      allow(subject).to receive(:version_is_less).and_return(false)
      allow(subject).to receive(:sleep)

      output_hash = {
        'classifier-service' => {}
      }
      output_stub = Object.new
      allow(output_stub).to receive(:stdout)
      expect(subject).to receive(:on).exactly(9).times.and_return(output_stub)
      allow(JSON).to receive(:parse).and_return(output_hash)
      allow(subject).to receive(:fail_test)
      subject.check_console_status_endpoint({})
    end

    it 'yields false to repeat_fibonacci_style_for when JSON::ParserError occurs' do
      allow(subject).to receive(:options).and_return({})
      allow(subject).to receive(:version_is_less).and_return(false)
      allow(subject).to receive(:sleep)

      output_stub = Object.new
      # empty string causes JSON::ParserError
      allow(output_stub).to receive(:stdout).and_return('')
      expect(subject).to receive(:on).exactly(9).times.and_return(output_stub)
      allow(subject).to receive(:fail_test)
      subject.check_console_status_endpoint({})
    end

    it 'calls fail_test when no checks pass' do
      allow(subject).to receive(:options).and_return({})
      allow(subject).to receive(:version_is_less).and_return(false)

      allow(subject).to receive(:repeat_fibonacci_style_for).and_return(false)
      expect(subject).to receive(:fail_test)
      subject.check_console_status_endpoint({})
    end
  end

  describe '#check_puppetdb_status_endpoint' do
    it 'does not do anything if version is less than 2016.1.0' do
      allow(subject).to receive(:version_is_less).and_return(true)

      expect(subject).not_to receive(:on)
      subject.check_puppetdb_status_endpoint(unixhost)
    end

    it 'queries the allow-unauthenticated ssl status endpoint, not /pdb/meta (PE-45827)' do
      allow(subject).to receive(:version_is_less).and_return(false)
      allow(subject).to receive(:sleep)
      ssl_result = double(Beaker::Result, :stdout => '{"puppetdb-status":{"state":"running"}}', :exit_code => 0)
      expect(subject).to receive(:on).with(anything, %r{-k https://localhost:8081/status/v1/services/puppetdb-status}, anything).once.and_return(ssl_result)
      expect(subject).not_to receive(:on).with(anything, %r{/pdb/meta/}, anything)
      expect(subject).not_to receive(:on).with(anything, %r{http://localhost:8080/}, anything)

      expect { subject.check_puppetdb_status_endpoint(unixhost) }.not_to raise_error
    end

    context 'when the ssl endpoint never returns a running state (older or nonstandard config)' do
      it 'falls back to the cleartext status endpoint' do
        allow(subject).to receive(:version_is_less).and_return(false)
        allow(subject).to receive(:sleep)
        ssl_result = double(Beaker::Result, :stdout => '', :exit_code => 0)
        nonssl_result = double(Beaker::Result, :stdout => '{"puppetdb-status":{"state":"running"}}', :exit_code => 0)
        expect(subject).to receive(:on).with(anything, %r{-k https://localhost:8081/status/v1/services/puppetdb-status}, anything).once.ordered.and_return(ssl_result)
        expect(subject).to receive(:on).with(anything, %r{http://localhost:8080/status/v1/services/puppetdb-status}, anything).once.ordered.and_return(nonssl_result)

        expect { subject.check_puppetdb_status_endpoint(unixhost) }.not_to raise_error
      end
    end

    context 'when neither endpoint ever returns valid content' do
      it 'still fails the test, preserving the original PE-14934 race guard' do
        allow(subject).to receive(:version_is_less).and_return(false)
        allow(Timeout).to receive(:timeout).and_raise(Timeout::Error)
        expect(subject).to receive(:fail_test).with('PuppetDB took too long to start')

        subject.check_puppetdb_status_endpoint(unixhost)
      end
    end
  end

  describe '#get_puppet_agent_version' do

    context 'when the puppet_agent version is set on an argument' do

      it 'uses host setting over all others' do
        pa_version = 'pants of the dance'
        host_arg = { :puppet_agent_version => pa_version }
        local_options = { :puppet_agent_version => 'something else' }
        expect( subject.get_puppet_agent_version( host_arg, local_options ) ).to be === pa_version
      end

      it 'uses local options over all others (except host setting)' do
        pa_version = 'who did it?'
        local_options = { :puppet_agent_version => pa_version }
        expect( subject.get_puppet_agent_version( {}, local_options ) ).to be === pa_version
      end
    end

    context 'when the puppet_agent version has to be read dynamically' do

      def test_setup(mock_values={})
        json_hash    = mock_values[:json_hash]
        pa_version   = mock_values[:pa_version]
        pa_version ||= 'pa_version_' + rand(10 ** 5).to_s.rjust(5,'0') # 5 digit random number string
        json_hash  ||= "{ \"values\": { \"aio_agent_version\": \"#{pa_version}\" }}"

        allow( subject ).to receive( :master ).and_return( {} )
        result_mock = Object.new
        allow( result_mock ).to receive( :stdout ).and_return( json_hash )
        allow( result_mock ).to receive( :exit_code ).and_return( 0 )
        allow( subject ).to receive( :on ).and_return( result_mock )
        pa_version
      end

      it 'parses and returns the command output correctly' do
        pa_version = test_setup
        expect( subject.get_puppet_agent_version( {} ) ).to be === pa_version
      end

      it 'saves the puppet_agent version in the local_options argument' do
        pa_version = test_setup
        local_options_hash = {}
        subject.get_puppet_agent_version( {}, local_options_hash )
        expect( local_options_hash[:puppet_agent_version] ).to be === pa_version
      end

    end

    context 'failures' do

      def test_setup(mock_values)
        exit_code   = mock_values[:exit_code] || 0
        json_hash   = mock_values[:json_hash]
        pa_version  = 'pa_version_'
        pa_version << rand(10 ** 5).to_s.rjust(5,'0') # 5 digit random number string
        json_hash ||= "{ \"values\": { \"aio_agent_build\": \"#{pa_version}\" }}"

        allow( subject ).to receive( :master ).and_return( {} )
        result_mock = Object.new
        allow( result_mock ).to receive( :stdout ).and_return( json_hash )
        allow( result_mock ).to receive( :exit_code ).and_return( exit_code )
        allow( subject ).to receive( :on ).and_return( result_mock )
      end

      it 'fails if "puppet facts" does not succeed' do
        test_setup( :exit_code => 1 )
        expect { subject.get_puppet_agent_version( {} ) }.to raise_error( ArgumentError )
      end

      it 'fails if neither fact exists' do
        test_setup( :json_hash => "{ \"values\": {}}" )
        expect { subject.get_puppet_agent_version( {} ) }.to raise_error( ArgumentError )
      end
    end
  end

  def assert_meep_conf_edit(input, output, path, &test)
    # mock reading pe.conf
    expect(master).to receive(:exec).with(
      have_attributes(:command => match(%r{cat #{path}})),
      anything
    ).and_return(
      double('result', :stdout => input)
    )

    # mock writing pe.conf and check for parameters
    expect(subject).to receive(:create_remote_file).with(
      master,
      path,
      output
    )

    yield
  end

  describe 'configure_puppet_agent_service' do
    let(:pe_version) { '2018.1.0' }
    let(:master) { hosts[0] }

    before(:each) do
      hosts.each { |h| h[:pe_ver] = pe_version }
      allow( subject ).to receive( :hosts ).and_return( hosts )
    end

    it 'requires parameters' do
      expect { subject.configure_puppet_agent_service }.to raise_error(ArgumentError, /wrong number/)
    end

    context 'master prior to 2018.1.0' do
      let(:pe_version) { '2016.5.1' }

      it 'raises an exception about version' do
        expect { subject.configure_puppet_agent_service({}) }.to(
          raise_error(StandardError, /Can only manage.*2018.1.0; tried.* 2016.5.1/)
        )
      end
    end

    context '2018.1.0 master' do
      let(:pe_conf_path) { '/etc/puppetlabs/enterprise/conf.d/pe.conf' }
      let(:pe_conf) do
        <<-EOF
"node_roles": {
  "pe_role::monolithic::primary_master": ["#{master.name}"],
}
        EOF
      end
      let(:gold_pe_conf) do
        <<-EOF
"node_roles": {
  "pe_role::monolithic::primary_master": ["#{master.name}"],
}
"puppet_enterprise::profile::agent::puppet_service_managed": true
"puppet_enterprise::profile::agent::puppet_service_ensure": "stopped"
"puppet_enterprise::profile::agent::puppet_service_enabled": false
        EOF
      end

      it "modifies the agent puppet service settings in pe.conf" do
        assert_meep_conf_edit(pe_conf, gold_pe_conf, pe_conf_path) do
          subject.configure_puppet_agent_service(:ensure => 'stopped', :enabled => false)
        end
      end
    end
  end

  describe 'determine_higgs_answer' do
    it 'returns Y if the pe_ver is pre-meep' do
      expect(subject.determine_higgs_answer('2016.1.0')).to eq('Y')
    end
    it 'returns 1 if the pe_ver is less then 2018.1.3' do
      expect(subject.determine_higgs_answer('2018.1.0')).to eq('1')
    end
    it 'returns 2 if the pe_ver is greater then 2018.1.3' do
      expect(subject.determine_higgs_answer('2018.2.0')).to eq('2')
    end
    it 'returns 3 if the pe_ver is greater then 2019.0.1' do
      expect(subject.determine_higgs_answer('2019.0.2')).to eq('3')
    end
  end

  describe 'update_pe_conf' do
    let(:pe_version) { '2017.1.0' }
    let(:master) { hosts[0] }

    before(:each) do
      hosts.each { |h| h[:pe_ver] = pe_version }
      allow( subject ).to receive( :hosts ).and_return( hosts )
    end

    it 'requires parameters' do
      expect { subject.update_pe_conf}.to raise_error(ArgumentError, /wrong number/)
    end

    context '2017.1.0 master' do
      let(:pe_conf_path) { '/etc/puppetlabs/enterprise/conf.d/pe.conf' }
      let(:pe_conf) do
        <<-EOF
"node_roles": {
  "pe_role::monolithic::primary_master": ["#{master.name}"],
}
"namespace::removed": "bye"
"namespace::changed": "old"
        EOF
      end
      let(:gold_pe_conf) do
        <<-EOF
"node_roles": {
  "pe_role::monolithic::primary_master": ["#{master.name}"],
}

"namespace::changed": "new"
"namespace::add": "hi"
"namespace::add2": "other"
        EOF
      end

      it "adds, changes and removes hocon parameters from pe.conf" do
        assert_meep_conf_edit(pe_conf, gold_pe_conf, pe_conf_path) do
          subject.update_pe_conf(
            {
              "namespace::add"     => "hi",
              "namespace::changed" => "new",
              "namespace::removed" => nil,
              "namespace::add2"     => "other",
            }
          )
        end
      end
    end
  end

  describe 'sync_pe_conf' do
    let(:pe_conf_path) { '/etc/puppetlabs/enterprise/conf.d/pe.conf' }

    before(:each) do
      allow( subject ).to receive( :master ).and_return( 'testmaster' )
    end

    it "copies pe.conf from master to a host" do
      expect(subject).to receive(:scp_from).with('testmaster', pe_conf_path, %r{sync_pe_conf})
      expect(subject).to receive(:scp_to).with('host', %r{sync_pe_conf.*/pe\.conf}, pe_conf_path)
      subject.sync_pe_conf('host')
    end
  end

  describe 'create_or_update_node_conf' do
    let(:pe_version) { '2017.1.0' }
    let(:master) { hosts[0] }
    let(:node) { hosts[1] }
    let(:node_conf_path) { "/etc/puppetlabs/enterprise/conf.d/nodes/vm2.conf" }
    let(:node_conf) do
      <<-EOF
"namespace::removed": "bye"
"namespace::changed": "old"
      EOF
    end
    let(:updated_node_conf) do
      <<-EOF

"namespace::changed": "new"
"namespace::add": "hi"
      EOF
    end
    let(:created_node_conf) do
      <<-EOF
{
  "namespace::one": "red"
  "namespace::two": "blue"
}
      EOF
    end

    before(:each) do
      hosts.each { |h| h[:pe_ver] = pe_version }
      allow( subject ).to receive( :hosts ).and_return( hosts )
    end

    it 'requires parameters' do
      expect { subject.update_pe_conf}.to raise_error(ArgumentError, /wrong number/)
    end

    it 'creates a node file that did not exist' do
      expect(master).to receive(:file_exist?).with(node_conf_path).and_return(false)
      expect(master).to receive(:file_exist?).with("/etc/puppetlabs/enterprise/conf.d/nodes").and_return(false)
      expect(subject).to receive(:create_remote_file).with(master, node_conf_path, %Q|{\n}\n|)

      assert_meep_conf_edit(%Q|{\n}\n|, created_node_conf, node_conf_path) do
        subject.create_or_update_node_conf(
          node,
          {
            "namespace::one" => "red",
            "namespace::two" => "blue",
          },
        )
      end
    end

    it 'updates a node file that did exist' do
      assert_meep_conf_edit(node_conf, updated_node_conf, node_conf_path) do
        subject.create_or_update_node_conf(
          node,
          {
            "namespace::add"     => "hi",
            "namespace::changed" => "new",
            "namespace::removed" => nil,
          },
        )
      end
    end
  end

  describe "get_unwrapped_pe_conf_value" do
    let(:pe_version) { '2017.1.0' }
    let(:master) { hosts[0] }
    let(:pe_conf_path) { "/etc/puppetlabs/enterprise/conf.d/pe.conf" }
    let(:pe_conf) do
      <<-EOF
"namespace::bool": true
"namespace::string": "stringy"
"namespace::array": ["of", "things"]
"namespace::hash": {
  "foo": "a"
  "bar": "b"
}
      EOF
    end

    before(:each) do
      hosts.each { |h| h[:pe_ver] = pe_version }
      allow( subject ).to receive( :hosts ).and_return( hosts )
      expect(master).to receive(:exec).with(
        have_attributes(:command => match(%r{cat #{pe_conf_path}})),
        anything
      ).and_return(
        double('result', :stdout => pe_conf)
      )
    end

    it { expect(subject.get_unwrapped_pe_conf_value("namespace::bool")).to eq(true) }
    it { expect(subject.get_unwrapped_pe_conf_value("namespace::string")).to eq("stringy") }
    it { expect(subject.get_unwrapped_pe_conf_value("namespace::array")).to eq(["of","things"]) }
    it do
      expect(subject.get_unwrapped_pe_conf_value("namespace::hash")).to eq({
        'foo' => 'a',
        'bar' => 'b',
      })
    end
  end
end
