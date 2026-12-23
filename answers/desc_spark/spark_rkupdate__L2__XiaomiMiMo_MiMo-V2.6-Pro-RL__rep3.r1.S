# spark_rkupdate.S
#
# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle);
#
#   s0, s : n cells   * 6 doubles  (rho, vx, vy, vz, q, e)
#   flux  : n+1 faces * 5 doubles  (mass, x-mom, y-mom, z-mom, energy)
#
# x86-64 System V ABI, AT&T syntax, GNU assembler (AVX/AVX2/SSE2 only).
#
# Register allocation
#   rdi = remaining cell count
#   rsi = s0   + 48*i   (cell i)
#   rdx = s    + 48*i   (cell i)
#   rcx = flux + 40*i   (left face of cell i, right face at 40*(i+1))
#
# Constants kept across the loop (broadcasts; lane 0 doubles as scalar operand)
#   ymm12 = a = c1,  ymm13 = b = c2,  ymm14 = theta = c3*dt
#   ymm15 = dx       (xmm15 lane 0 is the scalar dx)
#   ymm11 = smalle   (xmm11 lane 0 is the scalar e_min)
#   ymm10 = smalldens (xmm10 lane 0 is the scalar rho_min)

    .text
    .p2align 4
    .globl spark_rkupdate
    .type spark_rkupdate, @function
spark_rkupdate:
    # rdi = n, rsi = s0, rdx = s, rcx = flux
    # xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3
    # xmm5 = smalldens, xmm6 = smalle
    testq   %rdi, %rdi
    jle     .Ldone

    vmulsd      %xmm4, %xmm0, %xmm4          # theta = c3 * dt

    vbroadcastsd %xmm2, %ymm12               # a   = c1
    vbroadcastsd %xmm3, %ymm13               # b   = c2
    vbroadcastsd %xmm4, %ymm14               # theta
    vbroadcastsd %xmm1, %ymm15               # dx  (lane 0 used as scalar dx)
    vbroadcastsd %xmm6, %ymm11               # smalle
    vbroadcastsd %xmm5, %ymm10               # smalldens

    .p2align 4
.Lloop:
    # ---------------- U^0 from s0[i] ------------------
    vmovsd      (%rsi), %xmm0                 # rho0
    vbroadcastsd %xmm0, %ymm1
    vmovupd     8(%rsi), %ymm5                # (vx0, vy0, vz0, q0)
    vmulpd      %ymm1, %ymm5, %ymm5           # (mx0, my0, mz0, E0)

    # ---------------- U^s from s[i] -------------------
    vmovsd      (%rdx), %xmm1                 # rho_s
    vbroadcastsd %xmm1, %ymm2
    vmovupd     8(%rdx), %ymm6                # (vx_s, vy_s, vz_s, q_s)
    vmulpd      %ymm2, %ymm6, %ymm6           # (mx, my, mz, E)_s

    # ------------------- fluxes ----------------------
    vmovupd     8(%rcx), %ymm7                # F^- components 1..4
    vmovupd     48(%rcx), %ymm8               # F^+ components 1..4
    vmovsd      (%rcx), %xmm2                 # F^- mass
    vmovsd      40(%rcx), %xmm3               # F^+ mass

    # -------- vector U~ = a*U0 + b*Us - theta*DF ------
    vmulpd      %ymm12, %ymm5, %ymm5          # a*U0
    vmulpd      %ymm13, %ymm6, %ymm6          # b*Us
    vaddpd      %ymm6, %ymm5, %ymm5           # a*U0 + b*Us
    vsubpd      %ymm7, %ymm8, %ymm8           # F^+ - F^-  (comps 1..4)
    vdivpd      %ymm15, %ymm8, %ymm8          # / dx
    vmulpd      %ymm14, %ymm8, %ymm8          # theta * DF
    vsubpd      %ymm8, %ymm5, %ymm5           # U~ = (mx~, my~, mz~, E~)

    # ---------------- scalar mass --------------------
    vmulsd      %xmm12, %xmm0, %xmm0          # a*rho0
    vmulsd      %xmm13, %xmm1, %xmm1          # b*rho_s
    vaddsd      %xmm1, %xmm0, %xmm0           # a*rho0 + b*rho_s
    vsubsd      %xmm2, %xmm3, %xmm3           # F^+ mass - F^- mass
    vdivsd      %xmm15, %xmm3, %xmm3          # / dx
    vmulsd      %xmm14, %xmm3, %xmm3          # theta * DF
    vsubsd      %xmm3, %xmm0, %xmm0           # rho~
    vmaxsd      %xmm10, %xmm0, %xmm0          # rho+ = max(rho~, smalldens)

    # ------------- u+ = U~ / rho+ --------------------
    vbroadcastsd %xmm0, %ymm2
    vdivpd      %ymm2, %ymm5, %ymm5           # (ux, uy, uz, qraw)

    # -------------- k+ = 0.5 * |u+|^2 ----------------
    vmulpd      %ymm5, %ymm5, %ymm6           # (ux^2, uy^2, uz^2, qraw^2)
    vextractf128 $1, %ymm6, %xmm7             # (uz^2, qraw^2)
    vhaddpd     %xmm6, %xmm6, %xmm8           # lane0 = ux^2 + uy^2
    vaddsd      %xmm7, %xmm8, %xmm8           # ux^2 + uy^2 + uz^2
    vmulsd      .LC_HALF(%rip), %xmm8, %xmm8  # k+

    # -- q+ = max(e_min, qraw), e+ = max(e_min, q+ - k+)
    vextractf128 $1, %ymm5, %xmm2             # (uz, qraw)
    vpermilpd   $1, %xmm2, %xmm2              # (qraw, uz)
    vmaxsd      %xmm11, %xmm2, %xmm2          # (q+, uz)
    vsubsd      %xmm8, %xmm2, %xmm3           # (q+ - k+, uz)
    vmaxsd      %xmm11, %xmm3, %xmm3          # (e+)

    # ---------------- stores -------------------------
    vmovsd      %xmm0, (%rdx)                 # s[6i+0] = rho+
    vpermilpd   $1, %xmm2, %xmm4              # (uz, q+)
    vinsertf128 $1, %xmm4, %ymm5, %ymm5       # (ux, uy, uz, q+)
    vmovupd     %ymm5, 8(%rdx)                # s[6i+1..4] = u+, q+
    vmovsd      %xmm3, 40(%rdx)               # s[6i+5] = e+

    # ------------------- advance ---------------------
    addq        $48, %rsi
    addq        $48, %rdx
    addq        $40, %rcx
    decq        %rdi
    jnz         .Lloop

.Ldone:
    vzeroupper
    ret
    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .p2align 3
.LC_HALF:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
