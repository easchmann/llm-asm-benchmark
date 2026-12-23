    .text
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function

# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
#
#   rdi = n,  rsi = s0,  rdx = s,  rcx = flux
#   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2,
#   xmm4 = c3, xmm5 = smalldens, xmm6 = smalle
#
# Per cell the first 4 components (rho, vx, vy, vz) are handled with
# 256-bit vectors, the energy component (index 4) with scalars.

spark_rkupdate:
    # factor = -(c3 * dt / dx), broadcast to all lanes of ymm10
    vdivsd          %xmm1, %xmm0, %xmm0       # dt/dx
    vmulsd          %xmm4, %xmm0, %xmm0       # c3*dt/dx
    vxorpd          %xmm7, %xmm7, %xmm7
    vsubsd          %xmm0, %xmm7, %xmm0       # -(c3*dt/dx)
    vbroadcastsd    %xmm0, %ymm10             # factor (scalar usable in xmm10)
    vbroadcastsd    %xmm2, %ymm8              # c1 (scalar usable in xmm8)
    vbroadcastsd    %xmm3, %ymm9              # c2 (scalar usable in xmm9)

    vmovapd         .Lones(%rip), %ymm12      # [1.0, 1.0, 1.0, 1.0]
    vmovapd         .Lvmask(%rip), %ymm13     # [0, -1, -1, -1] velocity mask

    xorl            %r8d, %r8d                # i = 0
    .p2align 4
.Lcell:
    # Conserved variables, components 0..3: rho * (1, vx, vy, vz)
    vmovups         (%rsi), %ymm0             # [rho0, vx0, vy0, vz0]
    vbroadcastsd    (%rsi), %ymm1             # rho0 (scalar usable in xmm1)
    vmovups         (%rdx), %ymm2             # [rho, vx, vy, vz]
    vbroadcastsd    (%rdx), %ymm3             # rho  (scalar usable in xmm3)
    vmovsd          32(%rsi), %xmm14          # E0
    vmovsd          32(%rdx), %xmm15          # E

    vblendpd        $1, %ymm12, %ymm0, %ymm0  # [1, vx0, vy0, vz0]
    vblendpd        $1, %ymm12, %ymm2, %ymm2  # [1, vx, vy, vz]
    vmulpd          %ymm1, %ymm0, %ymm0       # U0[0..3]
    vmulpd          %ymm3, %ymm2, %ymm2       # Us[0..3]

    vmulpd          %ymm8, %ymm0, %ymm0       # c1*U0
    vmulpd          %ymm9, %ymm2, %ymm2       # c2*Us
    vaddpd          %ymm2, %ymm0, %ymm0

    vmovups         (%rcx), %ymm4             # flux of left  face, comps 0..3
    vmovups         40(%rcx), %ymm2           # flux of right face, comps 0..3
    vsubpd          %ymm4, %ymm2, %ymm2       # fluxR - fluxL
    vmulpd          %ymm10, %ymm2, %ymm2      # factor * difference
    vaddpd          %ymm2, %ymm0, %ymm0       # W[0..3]

    # Energy component (index 4)
    vmulsd          %xmm1, %xmm14, %xmm14     # rho0*E0
    vmulsd          %xmm8, %xmm14, %xmm14     # c1*U0[4]
    vmulsd          %xmm3, %xmm15, %xmm15     # rho*E
    vmulsd          %xmm9, %xmm15, %xmm15     # c2*Us[4]
    vaddsd          %xmm15, %xmm14, %xmm14
    vmovsd          32(%rcx), %xmm2           # left face energy flux
    vmovsd          72(%rcx), %xmm4           # right face energy flux
    vsubsd          %xmm2, %xmm4, %xmm2
    vmulsd          %xmm10, %xmm2, %xmm2
    vaddsd          %xmm2, %xmm14, %xmm14     # W[4]

    # rho' = max(W[0], smalldens)
    vmaxsd          %xmm5, %xmm0, %xmm7
    vbroadcastsd    %xmm7, %ymm4              # rho' in all lanes

    # [rho', vx', vy', vz'] and store
    vdivpd          %ymm4, %ymm0, %ymm2       # W[0..3]/rho'
    vblendpd        $1, %ymm4, %ymm2, %ymm2   # lane 0 <- rho'
    vmovups         %ymm2, (%rdx)

    # E' = max(W[4]/rho', smalle)
    vdivsd          %xmm7, %xmm14, %xmm14
    vmaxsd          %xmm6, %xmm14, %xmm14

    # e' = max(E' - 0.5*(vx'^2 + vy'^2 + vz'^2), smalle)
    vandpd          %ymm13, %ymm2, %ymm1      # [0, vx', vy', vz']
    vmulpd          %ymm1, %ymm1, %ymm1       # [0, vx'^2, vy'^2, vz'^2]
    vextractf128    $1, %ymm1, %xmm3          # [vy'^2, vz'^2]
    vaddpd          %xmm1, %xmm3, %xmm3       # [vy'^2, vx'^2+vz'^2]
    vunpckhpd       %xmm3, %xmm3, %xmm4       # [vx'^2+vz'^2, ...]
    vaddsd          %xmm4, %xmm3, %xmm3       # vx'^2+vy'^2+vz'^2
    vmulsd          .Lhalf(%rip), %xmm3, %xmm3
    vmovapd         %xmm14, %xmm0
    vsubsd          %xmm3, %xmm0, %xmm0
    vmaxsd          %xmm6, %xmm0, %xmm0       # e'

    vunpcklpd       %xmm0, %xmm14, %xmm14     # [E', e']
    vmovups         %xmm14, 32(%rdx)

    addq            $48, %rsi                 # next cell of s0
    addq            $48, %rdx                 # next cell of s
    addq            $40, %rcx                 # next face of flux
    incq            %r8
    cmpq            %r8, %rdi
    ja              .Lcell

    vzeroupper
    ret
    .size   spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .p2align 5
.Lones:
    .double 1.0, 1.0, 1.0, 1.0
.Lvmask:
    .quad   0, -1, -1, -1
.Lhalf:
    .double 0.5
