%global debug_package %{nil}
%global _build_id_links none
%global __provides_exclude_from ^${INSTALL_DIR}/.*$
%global __requires_exclude ^(${RPM_PRIVATE_LIBS})

Name: ${PACKAGE_NAME}
Version: ${PACKAGE_VERSION}
Release: ${RPM_RELEASE}%{?dist}
Summary: Open source SSH & SFTP client, for mobile and desktop
License: ${APP_LICENSE}
URL: ${APP_HOMEPAGE}
Vendor: cliq-ssh
Packager: cliq-ssh <dev@cliq.sh>
Group: Applications/Internet
BuildArch: ${PACKAGE_ARCH}

%description
${APP_DESCRIPTION}

%install
cp -a ${PACKAGING_DIRECTORY}/. %{buildroot}/

%files -f ${RPM_FILE_LIST}
