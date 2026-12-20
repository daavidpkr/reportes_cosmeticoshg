class OrganizationIdentity {
  const OrganizationIdentity({
    required this.organizationId,
    required this.displayName,
    required this.legalName,
    required this.taxId,
    required this.address,
    this.commercialName = '',
  });

  final String organizationId;
  final String displayName;
  final String legalName;
  final String taxId;
  final String address;
  final String commercialName;

  static const noDisponible = 'No disponible';
  static const cosmeticosHgId = '5d8b40ec-a782-47d5-bdd0-86bd70ff1a9c';

  static const cosmeticosHg = OrganizationIdentity(
    organizationId: cosmeticosHgId,
    displayName: 'Cosméticos HG',
    legalName: 'GIRON SOTO HENRY FABIAN',
    taxId: '1103433114001',
    address: 'Parroquia Tarqui, barrio Las Américas',
    commercialName: 'Cosméticos HG',
  );

  static OrganizationIdentity forOrganization(String? organizationId) {
    if (organizationId?.trim() == cosmeticosHgId) return cosmeticosHg;
    return const OrganizationIdentity(
      organizationId: '',
      displayName: noDisponible,
      legalName: noDisponible,
      taxId: noDisponible,
      address: noDisponible,
    );
  }
}
