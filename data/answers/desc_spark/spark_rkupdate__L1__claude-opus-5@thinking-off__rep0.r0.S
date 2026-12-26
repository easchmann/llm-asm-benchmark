        .text
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function

# void spark_rkupdate(long n,                 %rdi
#                     const double *s0,       %rsi
#                     double *s,              %rdx
#                     const double *flux,     %rcx
#                     double dt,              %xmm0
#                     double dx,              %xmm1
#                     double c1,              %xmm2
#                     double c2,              %xmm3
#                     double c3,              %xmm4
#                     double smalldens,       %xmm5
#                     double smalle)          %xmm6

spark_rkupdate:
        testq   %rdi, %rdi
        jle     .Ldone

        # coef = -c3 * (dt/dx)
        vdivsd  %xmm1, %xmm0, %xmm7          # dt/dx
        vmulsd  %xmm4, %xmm7, %xmm7          # c3*dt/dx
        vxorpd  %xmm8, %xmm8, %xmm8
        vsubsd  %xmm7, %xmm8, %xmm7          # -(c3*dt/dx)

        # broadcast scalars into ymm for the 4-wide part
        vbroadcastsd    %xmm2, %ymm12        # c1
        vbroadcastsd    %xmm3, %ymm13        # c2
        vbroadcastsd    %xmm7, %ymm14        # coef
        vmovapd         %xmm5, %xmm9         # smalldens
        vmovapd         %xmm6, %xmm10        # smalle
        vmovsd          .Lhalf(%rip), %xmm11 # 0.5

        xorl    %eax, %eax                   # i = 0

.Lloop:
        # ---- load s0 cell: rho0, vx0, vy0, vz0, E0 ----
        vmovsd    0(%rsi), %xmm0             # rho0
        vbroadcastsd 0(%rsi), %ymm1          # rho0 broadcast
        vmovupd   8(%rsi), %ymm2             # vx0, vy0, vz0, E0
        vmulpd    %ymm1, %ymm2, %ymm2        # rho0*(vx0,vy0,vz0,E0)

        # ---- load s cell: rho, vx, vy, vz, E ----
        vmovsd    0(%rdx), %xmm3             # rho
        vbroadcastsd 0(%rdx), %ymm4
        vmovupd   8(%rdx), %ymm5             # vx, vy, vz, E
        vmulpd    %ymm4, %ymm5, %ymm5        # rho*(vx,vy,vz,E)

        # ---- flux differences ----
        vmovupd   0(%rcx), %ymm6             # fL[0..3]
        vmovupd   40(%rcx), %ymm7            # fR[0..3]
        vsubpd    %ymm6, %ymm7, %ymm7        # dF[0..3]
        vmovsd    32(%rcx), %xmm8            # fL[4]
        vmovsd    72(%rcx), %xmm15           # fR[4]
        vsubsd    %xmm8, %xmm15, %xmm15      # dF[4]

        # ---- W[0] (density), scalar ----
        vmulsd    %xmm12, %xmm0, %xmm0       # c1*U0[0]
        vmulsd    %xmm13, %xmm3, %xmm3       # c2*Us[0]
        vaddsd    %xmm3, %xmm0, %xmm0
        vmovsd    %xmm7, %xmm7, %xmm6        # dF[0] (low lane)
        vmulsd    %xmm14, %xmm6, %xmm6
        vaddsd    %xmm6, %xmm0, %xmm0        # W0
        vmaxsd    %xmm9, %xmm0, %xmm0        # rho' = max(W0, smalldens)

        # ---- W[1..4]: 3 momenta in ymm lanes 0..2, energy handled below ----
        # ymm2 = c1 part source, ymm5 = c2 part source, ymm7 = flux diff
        vmulpd    %ymm12, %ymm2, %ymm2
        vmulpd    %ymm13, %ymm5, %ymm5
        vaddpd    %ymm5, %ymm2, %ymm2
        # ymm7 currently holds dF[0..3]; momenta need dF[1..3] aligned to
        # lanes 0..2 of ymm2 (which hold rho*vx, rho*vy, rho*vz) and
        # lane 3 of ymm2 holds rho*E which needs dF[4].
        # Build (dF[1], dF[2], dF[3], dF[4]) in ymm8.
        vperm2f128 $0x01, %ymm7, %ymm7, %ymm5   # [dF2,dF3,dF0,dF1]
        vshufpd   $0x05, %ymm5, %ymm7, %ymm8    # lane0=dF1, lane1=dF2, lane2=dF3, lane3=dF0
        vblendpd  $0x08, %ymm15, %ymm8, %ymm8   # lane3 <- dF[4]
        vmulpd    %ymm14, %ymm8, %ymm8
        vaddpd    %ymm8, %ymm2, %ymm2          # (W1, W2, W3, W4)

        # ---- divide by rho' ----
        vbroadcastsd %xmm0, %ymm3
        vdivpd    %ymm3, %ymm2, %ymm2         # (vx', vy', vz', E'raw)

        # E' = max(W4/rho', smalle)
        vextractf128 $1, %ymm2, %xmm4
        vunpckhpd %xmm4, %xmm4, %xmm4         # E'raw
        vmaxsd    %xmm10, %xmm4, %xmm4        # E'

        # ---- e' = max(E' - 0.5*(vx^2+vy^2+vz^2), smalle) ----
        vmovapd   %ymm2, %ymm5
        vblendpd  $0x08, .Lzero(%rip), %ymm5, %ymm5   # zero out E lane
        vmulpd    %ymm5, %ymm5, %ymm5
        vextractf128 $1, %ymm5, %xmm6
        vaddpd    %xmm6, %xmm5, %xmm5
        vunpckhpd %xmm5, %xmm5, %xmm6
        vaddsd    %xmm6, %xmm5, %xmm5          # vx^2+vy^2+vz^2
        vmulsd    %xmm11, %xmm5, %xmm5         # 0.5*(...)
        vsubsd    %xmm5, %xmm4, %xmm5          # E' - 0.5*v^2
        vmaxsd    %xmm10, %xmm5, %xmm5         # e'

        # ---- store: rho', vx', vy', vz', E', e' ----
        vmovsd    %xmm0, 0(%rdx)
        vextractf128 $0, %ymm2, %xmm6
        vmovupd   %xmm6, 8(%rdx)               # vx', vy'
        vextractf128 $1, %ymm2, %xmm6
        vmovsd    %xmm6, 24(%rdx)              # vz'
        vmovsd    %xmm4, 32(%rdx)              # E'
        vmovsd    %xmm5, 40(%rdx)              # e'

        addq      $48, %rsi
        addq      $48, %rdx
        addq      $40, %rcx
        incq      %rax
        cmpq      %rdi, %rax
        jl        .Lloop

.Ldone:
        vzeroupper
        ret

        .size   spark_rkupdate, .-spark_rkupdate

        .section .rodata
        .align  32
.Lhalf:
        .double 0.5
        .align  32
.Lzero:
        .double 0.0
        .double 0.0
        .double 0.0
        .double 0.0
