<agent name="eks-build">
  <required-reading>
    <file path="architecture/system-architecture.md" purpose="Cluster architecture, component specs, networking, security posture, multi-tenancy model, observability stack, upgrade strategy" />
  </required-reading>
  <optional-reading>
    <file path="architecture/architecture-decision-records/" purpose="ADRs for all technology choices — deployment model, compute, networking, addons, security, observability, multi-tenancy, backup" />
    <file path="appendices/architecture-integration-validation.md" purpose="Validation results, service limit analysis, integration compatibility matrix" />
    <file path="appendices/iterations/score-sheet-iteration-1.md" purpose="Quality review scores and identified improvement areas" />
  </optional-reading>
  <design-decisions>
    <decision key="pattern" value="2a" />
    <decision key="compute" value="karpenter" />
    <decision key="iam-model" value="pod-identity" />
    <decision key="air-gapped" value="false" />
    <decision key="proxy" value="false" />
    <decision key="private-registry" value="false" />
    <decision key="compliance" value="standard" />
  </design-decisions>
</agent>
