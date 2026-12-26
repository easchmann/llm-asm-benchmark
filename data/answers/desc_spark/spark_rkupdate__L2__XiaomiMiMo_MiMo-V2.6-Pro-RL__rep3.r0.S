# spark_rkupdate.S
#
# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle);
#
# s0, s : n cells, 6 doubles per cell  (rho, vx, vy, vz, q, e)
# flux  : n+1 faces, 5 doubles per face (mass, x-mom, y-mom, z-mom, energy)
#
# x86-64 System V ABI, AT&T syntax, GNU assembler.  Only AVX/SSE2 code below.
#
# Loop registers
#   rdi = remaining cell count
#   rsi = s0   + 48*i      (cell i base)
#   rdx = s    + 48*i      (cell i base)
#   rcx = flux + 40*i      (base of the left face of cell i)
#   ymm12 = a = c1, ymm13 = b = c2, ymm14 = theta = c3*dt, ymm15 = dx   (broadcasts)
#   ymm11 = smalle (broadcast, also used as scalar e_min through xmm11)
#   xmm1  = smalldens
#
# Vector lanes hold (x-mom, y-mom, z-mom, energy), i.e. components 1..4 of a cell
# and components 1..4 of a face; the mass component is handled in scalar registers.

    .text
    .p2align 4
    .globl spark_rkupdate
    .type spark_rkupdate, @function
spark_rkupdate:
    # rdi = n, rsi = s0, rdx = s, rcx = flux
    # xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3
    # xmm5 = smalldens, xmm6 = smalle
    testq   %rdi, %rdi
    jle    .Ldone

    # theta = c3 * dt
    vmulsd   %xmm0, %xmm4, %xmm4

    vbroadcastsd %xmm2, %ymm12          # a = c1
    vbroadcastsd %xmm3, %ymm13          # b = c2
    vbroadcastsd %xmm4, %ymm14          # theta
    vbroadcastsd %xmm1, %ymm15          # dx
    vbroadcastsd %xmm6, %ymm11          # smalle
    vmovsd   %xmm5, %xmm1               # smalldens (xmm1 free now)

    .p2align 4
.Lloop:
    # -------------------- U^0 from s0[i] --------------------
    vmovsd      (%rsi), %xmm5           # rho0
    vmovupd     8(%rsi), %ymm6          # (vx0, vy0, vz0, q0)
    vbroadcastsd %xmm5, %ymm7
    vmulpd      %ymm7, %ymm6, %ymm6     # -> (mx0, my0, mz0, E0)

    # -------------------- U^s from s[i] ---------------------
    vmovsd      (%rdx), %xmm7           # rho_s
    vmovupd     8(%rdx), %ymm8          # (vx_s, vy_s, vz_s, q_s)
    vbroadcastsd %xmm7, %ymm9
    vmulpd      %ymm9, %ymm8, %ymm8     # -> (mx, my, mz, E)_s

    # ---------------------- fluxes -------------------------
    vmovupd     8(%rcx), %ymm9          # F^- comps 1..4
    vmovupd     48(%rcx), %ymm10        # F^+ comps 1..4
    vmovsd      (%rcx), %xmm2           # F^- mass
    vmovsd      40(%rcx), %xmm3         # F^+ mass

    # ---------------- vector conservative update -----------
    vmulpd      %ymm12, %ymm6, %ymm6    # a*U0
    vmulpd      %ymm13, %ymm8, %ymm8    # b*Us
    vaddpd      %ymm8, %ymm6, %ymm6     # a*U0 + b*Us
    vsubpd      %ymm9, %ymm10, %ymm10   # (F^+ - F^-) comps 1..4
    vdivpd      %ymm15, %ymm10, %ymm10  # / dx
    vmulpd      %ymm14, %ymm10, %ymm10  # theta*DF
    vsubpd      %ymm10, %ymm6, %ymm6    # U~ = a*U0 + b*Us - theta*DF

    # ---------------- scalar mass update -------------------
    vmulsd      %xmm12, %xmm5, %xmm5    # a*rho0
    vmulsd      %xmm13, %xmm7, %xmm7    # b*rho_s
    vaddsd      %xmm7, %xmm5, %xmm5     # a*rho0 + b*rho_s
    vsubsd      %xmm2, %xmm3, %xmm3     # F^+ mass - F^- mass
    vdivsd      %xmm15, %xmm3, %xmm3    # / dx
    vmulsd      %xmm14, %xmm3, %xmm3    # theta*DF
    vsubsd      %xmm3, %xmm5, %xmm5     # rho~
    vmaxsd      %xmm1, %xmm5, %xmm5     # rho+ = max(rho~, smalldens)

    # ------------- u+, q+ : divide by rho+ -----------------
    vbroadcastsd %xmm5, %ymm7
    vdivpd      %ymm7, %ymm6, %ymm6     # (ux, uy, uz, E~/rho+)
    vblendpd    $0x8, %ymm11, %ymm6, %ymm7
    vmaxpd      %ymm7, %ymm6, %ymm6     # lane3 = q+ = max(small e, E~/rho+)

    # ------------------- store (rho+, u+, q+) -------------
    vmovsd      %xmm5, (%rdx)           # s[6i+0] = rho+
    vmovupd     %ymm6, 8(%rdx)          # s[6i+1..4] = u+, q+

    # ------------- k+ = 0.5*(ux*ux+uy*uy+uz*uz) -----------
    vmulpd      %ymm6, %ymm6, %ymm8     # (ux^2, uy^2, uz^2, q+^2)
    vextractf128 $1, %ymm8, %xmm9       # (uz^2, q+^2)
    vhaddpd     %xmm8, %xmm8, %xmm10    # lane0 = ux^2+uy^2
    vaddsd      %xmm9, %xmm10, %xmm10   # ux^2+uy^2+uz^2
    vmulsd      .LC_HALF(%rip), %xmm10, %xmm10   # k+

    # ------- e+ = max(small e, q+ - k+) -------------------
    vextractf128 $1, %ymm6, %xmm7       # (uz, q+)
    vpermilpd   $1, %xmm7, %xmm7        # (q+, uz)
    vsubsd      %xmm10, %xmm7, %xmm7    # q+ - k+
    vmaxsd      %xmm11, %xmm7, %xmm7    # e+
    vmovsd      %xmm7, 40(%rdx)         # s[6i+5] = e+

    # ------------------- advance --------------------------
    addq        $48, %rsi
    addq        $48, %rdx
    addq        $40, %rcx
    decq        %rdi
    jnz        .Lloop

.Ldone:
    vzeroupper
    ret
    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .p2align 3
.LC_HALF:
    .double 0.5
