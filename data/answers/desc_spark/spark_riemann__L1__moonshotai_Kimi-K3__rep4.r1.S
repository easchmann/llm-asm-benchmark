# spark_riemann: HLL/HLLE/HLLC Riemann fluxes (x86-64, AVX, AT&T syntax)
# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny, double *flux)
#   rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, xmm0 = tiny, r9 = flux
#
# Stack frame (192 bytes, rsp-relative):
#   0   : SL
#   8   : SR
#   16  : U_L (5 doubles)
#   56  : U_R (5 doubles)
#   96  : F_L (5 doubles)
#   136 : F_R (5 doubles)
#   176 : S (HLLC star speed scratch)
#
# Loop invariants: xmm14 = tiny, ymm15 = 1.0 broadcast.
# (Neither may be clobbered inside the loop: U = rho*(1,u,v,w) is built
#  from ymm15 every iteration.)

    .text
    .globl  spark_riemann
    .type   spark_riemann, @function
spark_riemann:
    pushq   %rbx
    movq    %r8, %rbx                       # hybrid
    subq    $192, %rsp
    vmovaps %xmm0, %xmm14                   # tiny
    vbroadcastsd .LC_one(%rip), %ymm15      # 1.0
    xorl    %r10d, %r10d                    # f = 0

    .p2align 4
.Lface_loop:
    imulq   $56, %r10, %rax                 # byte offset of state f-1/f in qp/qm
    imulq   $40, %r10, %r11                 # byte offset of flux face f

    # ---- load L state = qp[7f+..] ----
    vmovupd (%rdx,%rax), %ymm0              # rho_L, u_L, v_L, w_L
    vmovsd 32(%rdx,%rax), %xmm1             # p_L
    vmovsd 40(%rdx,%rax), %xmm2             # gamma_L
    vmovsd 48(%rdx,%rax), %xmm3             # re_L
    # ---- load R state = qm[7(f+1)+..] ----
    vmovupd 56(%rsi,%rax), %ymm4            # rho_R, u_R, v_R, w_R
    vmovsd 88(%rsi,%rax), %xmm5             # p_R
    vmovsd 96(%rsi,%rax), %xmm6             # gamma_R
    vmovsd 104(%rsi,%rax), %xmm7            # re_R

    # ---- check 0 < x < tiny for rho_L, p_L, rho_R, p_R ----
    vxorpd  %xmm13, %xmm13, %xmm13
    vcomisd %xmm13, %xmm0
    jbe     1f
    vcomisd %xmm14, %xmm0
    jb      .Lzero_face
1:  vcomisd %xmm13, %xmm1
    jbe     2f
    vcomisd %xmm14, %xmm1
    jb      .Lzero_face
2:  vcomisd %xmm13, %xmm4
    jbe     3f
    vcomisd %xmm14, %xmm4
    jb      .Lzero_face
3:  vcomisd %xmm13, %xmm5
    jbe     4f
    vcomisd %xmm14, %xmm5
    jb      .Lzero_face
4:

    # ---- sound speeds c = sqrt(gamma*p/rho) ----
    vmulsd  %xmm1, %xmm2, %xmm8
    vdivsd  %xmm0, %xmm8, %xmm8
    vsqrtsd %xmm8, %xmm8, %xmm8             # cL
    vmulsd  %xmm5, %xmm6, %xmm9
    vdivsd  %xmm4, %xmm9, %xmm9
    vsqrtsd %xmm9, %xmm9, %xmm9             # cR
    vunpckhpd %xmm0, %xmm0, %xmm10          # uL
    vunpckhpd %xmm4, %xmm4, %xmm11          # uR

    # ---- SL, SR ----
    vsubsd  %xmm8, %xmm10, %xmm12           # uL - cL
    vsubsd  %xmm9, %xmm11, %xmm13           # uR - cR
    vminsd  %xmm13, %xmm12, %xmm12          # SL
    vmovsd  %xmm12, (%rsp)
    vaddsd  %xmm8, %xmm10, %xmm12           # uL + cL
    vaddsd  %xmm9, %xmm11, %xmm13           # uR + cR
    vmaxsd  %xmm13, %xmm12, %xmm13          # SR
    vmovsd  %xmm13, 8(%rsp)

    # ---- U_L, F_L ----
    vbroadcastsd (%rdx,%rax), %ymm8         # rho_L x4
    vblendpd $1, %ymm15, %ymm0, %ymm9       # (1,u,v,w)
    vmulpd  %ymm9, %ymm8, %ymm10            # U_L[0..3] = rho*(1,u,v,w)
    vmovupd %ymm10, 16(%rsp)
    vxorpd  %ymm13, %ymm13, %ymm13
    vblendpd $1, %ymm13, %ymm0, %ymm11      # (0,u,v,w)
    vmulpd  %ymm11, %ymm11, %ymm11
    vextractf128 $1, %ymm11, %xmm12
    vaddpd  %xmm11, %xmm12, %xmm12          # (v^2, u^2+w^2)
    vunpckhpd %xmm12, %xmm12, %xmm9
    vaddsd  %xmm9, %xmm12, %xmm12           # ke = u^2+v^2+w^2
    vmulsd  %xmm8, %xmm12, %xmm12           # * rho
    vmulsd  .LC_half(%rip), %xmm12, %xmm12  # * 0.5
    vaddsd  %xmm3, %xmm12, %xmm12           # E_L = .5*rho*ke + re
    vmovsd  %xmm12, 48(%rsp)                # U_L[4]
    vunpckhpd %xmm0, %xmm0, %xmm9           # u
    vbroadcastsd %xmm9, %ymm9
    vmulpd  %ymm10, %ymm9, %ymm11           # U*u = rho*u*(1,u,v,w)
    vbroadcastsd %xmm1, %ymm9               # p x4
    vblendpd $13, %ymm13, %ymm9, %ymm9      # (0,p,0,0)
    vaddpd  %ymm9, %ymm11, %ymm11           # F_L[0..3]
    vmovupd %ymm11, 96(%rsp)
    vaddsd  %xmm1, %xmm12, %xmm8            # E+p
    vunpckhpd %xmm0, %xmm0, %xmm9           # u
    vmulsd  %xmm9, %xmm8, %xmm8
    vmovsd  %xmm8, 128(%rsp)                # F_L[4] = (E+p)*u

    # ---- U_R, F_R ----
    vbroadcastsd 56(%rsi,%rax), %ymm8       # rho_R x4
    vblendpd $1, %ymm15, %ymm4, %ymm9
    vmulpd  %ymm9, %ymm8, %ymm10
    vmovupd %ymm10, 56(%rsp)
    vxorpd  %ymm13, %ymm13, %ymm13
    vblendpd $1, %ymm13, %ymm4, %ymm11
    vmulpd  %ymm11, %ymm11, %ymm11
    vextractf128 $1, %ymm11, %xmm12
    vaddpd  %xmm11, %xmm12, %xmm12
    vunpckhpd %xmm12, %xmm12, %xmm9
    vaddsd  %xmm9, %xmm12, %xmm12
    vmulsd  %xmm8, %xmm12, %xmm12
    vmulsd  .LC_half(%rip), %xmm12, %xmm12
    vaddsd  %xmm7, %xmm12, %xmm12           # E_R
    vmovsd  %xmm12, 88(%rsp)                # U_R[4]
    vunpckhpd %xmm4, %xmm4, %xmm9
    vbroadcastsd %xmm9, %ymm9
    vmulpd  %ymm10, %ymm9, %ymm11
    vbroadcastsd %xmm5, %ymm9
    vblendpd $13, %ymm13, %ymm9, %ymm9
    vaddpd  %ymm9, %ymm11, %ymm11
    vmovupd %ymm11, 136(%rsp)               # F_R[0..3]
    vaddsd  %xmm5, %xmm12, %xmm8
    vunpckhpd %xmm4, %xmm4, %xmm9
    vmulsd  %xmm9, %xmm8, %xmm8
    vmovsd  %xmm8, 168(%rsp)                # F_R[4]

    # ---- choose scheme: hybrid && (shock[f-1] || shock[f]) -> HLLE ----
    testq   %rbx, %rbx
    jz      .Lhllc
    cmpq    $0, (%rcx,%r10,8)               # shock of cell f-1
    jne     .Lhlle
    cmpq    $0, 8(%rcx,%r10,8)              # shock of cell f
    jne     .Lhlle
    jmp     .Lhllc

    # ================= HLLE =================
.Lhlle:
    vxorpd  %xmm7, %xmm7, %xmm7
    vmovsd  (%rsp), %xmm0                   # SL
    vcomisd %xmm7, %xmm0
    ja      .Lcopy_FL                       # SL > 0 -> F_L
    vmovsd  8(%rsp), %xmm1                  # SR
    vcomisd %xmm7, %xmm1
    jb      .Lcopy_FR                       # SR < 0 -> F_R
    vmulsd  %xmm1, %xmm0, %xmm2             # SR*SL
    vsubsd  %xmm0, %xmm1, %xmm3             # SR - SL
    # energy component (scalar)
    vmovsd  128(%rsp), %xmm4                # F_L[4]
    vmulsd  %xmm1, %xmm4, %xmm4             # SR*F_L4
    vmovsd  168(%rsp), %xmm5                # F_R[4]
    vmulsd  %xmm0, %xmm5, %xmm5             # SL*F_R4
    vsubsd  %xmm5, %xmm4, %xmm4
    vmovsd  88(%rsp), %xmm6                 # U_R[4]
    vsubsd  48(%rsp), %xmm6, %xmm6          # U_R4 - U_L4
    vmulsd  %xmm2, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm4, %xmm4
    vdivsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, 32(%r9,%r11)
    # components 0..3 (vector)
    vbroadcastsd 8(%rsp), %ymm1             # SR
    vbroadcastsd (%rsp), %ymm0              # SL
    vmulpd  96(%rsp),  %ymm1, %ymm4         # SR*F_L
    vmulpd  136(%rsp), %ymm0, %ymm5         # SL*F_R
    vsubpd  %ymm5, %ymm4, %ymm4
    vmovupd 56(%rsp), %ymm6                 # U_R
    vsubpd  16(%rsp), %ymm6, %ymm6          # U_R - U_L
    vbroadcastsd %xmm2, %ymm2               # SR*SL
    vmulpd  %ymm2, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    vbroadcastsd %xmm3, %ymm3               # SR - SL
    vdivpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r9,%r11)
    jmp     .Lnext

    # ================= HLLC =================
.Lhllc:
    vxorpd  %xmm7, %xmm7, %xmm7
    vmovsd  (%rsp), %xmm0                   # SL
    vcomisd %xmm7, %xmm0
    jae     .Lcopy_FL                       # SL >= 0 -> F_L
    # reload scalars
    vmovsd  8(%rdx,%rax),  %xmm3            # u_L
    vmovsd  64(%rsi,%rax), %xmm4            # u_R
    vmovsd  32(%rdx,%rax), %xmm5            # p_L
    vmovsd  88(%rsi,%rax), %xmm6            # p_R
    vmovsd  16(%rsp), %xmm8                 # rho_L
    vmovsd  56(%rsp), %xmm9                 # rho_R
    # dL = rho_L*(SL-u_L), dR = rho_R*(SR-u_R)
    vsubsd  %xmm3, %xmm0, %xmm1
    vmulsd  %xmm8, %xmm1, %xmm1             # dL
    vmovsd  8(%rsp), %xmm2                  # SR
    vsubsd  %xmm4, %xmm2, %xmm10
    vmulsd  %xmm9, %xmm10, %xmm10           # dR
    # qs = (mR*(SR-uR) - mL*(SL-uL) + p_L - p_R)/(dR - dL)
    vmovsd  64(%rsp), %xmm11                # mR = U_R[1]
    vsubsd  %xmm4, %xmm2, %xmm12            # SR - u_R
    vmulsd  %xmm12, %xmm11, %xmm12          # mR*(SR-u_R)
    vmovsd  24(%rsp), %xmm13                # mL = U_L[1]
    vmovsd  (%rsp), %xmm11                  # SL
    vsubsd  %xmm3, %xmm11, %xmm11           # SL - u_L
    vmulsd  %xmm11, %xmm13, %xmm13          # mL*(SL-u_L)
    vsubsd  %xmm13, %xmm12, %xmm12
    vaddsd  %xmm5, %xmm12, %xmm12
    vsubsd  %xmm6, %xmm12, %xmm12           # numerator
    vsubsd  %xmm1, %xmm10, %xmm13           # denominator dR-dL
    vdivsd  %xmm13, %xmm12, %xmm12          # qs
    # ps = dL*(qs-u_L) + p_L
    vsubsd  %xmm3, %xmm12, %xmm13
    vmulsd  %xmm1, %xmm13, %xmm13
    vaddsd  %xmm5, %xmm13, %xmm13           # ps
    # select K and S
    vcomisd %xmm7, %xmm12
    jae     .Lstar_L                        # qs >= 0 : K=L, S=SL
    vcomisd %xmm7, %xmm2
    jae     .Lstar_R                        # SR >= 0 : K=R, S=SR
    jmp     .Lcopy_FR                       # else F = F_R

.Lstar_L:
    movl    $16, %r8d                       # offset of U_L
    vmovsd  %xmm0, 176(%rsp)                # S = SL
    # u_K = xmm3, dK = xmm1 already
    vmovsd  16(%rdx,%rax), %xmm9            # v_L
    vmovsd  24(%rdx,%rax), %xmm10           # w_L
    vmovaps %xmm5, %xmm11                   # p_K = p_L
    jmp     .Lstar_common
.Lstar_R:
    movl    $56, %r8d                       # offset of U_R
    vmovsd  %xmm2, 176(%rsp)                # S = SR
    vmovaps %xmm4, %xmm3                    # u_K = u_R
    vmovaps %xmm10, %xmm1                   # dK = dR
    vmovsd  72(%rsi,%rax), %xmm9            # v_R
    vmovsd  80(%rsi,%rax), %xmm10           # w_R
    vmovaps %xmm6, %xmm11                   # p_K = p_R

.Lstar_common:
    # 176(%rsp)=S, xmm12=qs, xmm13=ps, xmm3=u_K, xmm1=dK=rho_K*(S-u_K),
    # xmm9=v_K, xmm10=w_K, xmm11=p_K, r8=U_K stack offset
    # (xmm14=tiny and ymm15=1.0 are loop invariants and must NOT be touched)
    vmovsd  176(%rsp), %xmm0                # S
    vsubsd  %xmm12, %xmm0, %xmm0            # d = S - qs
    vdivsd  %xmm0, %xmm1, %xmm2             # Us0 = rho_K*(S-u_K)/d
    vmulsd  %xmm12, %xmm2, %xmm4            # Us1 = Us0*qs
    vmulsd  %xmm2, %xmm9,  %xmm5            # Us2 = v_K*Us0
    vmulsd  %xmm2, %xmm10, %xmm6            # Us3 = w_K*Us0
    # Us4 = (E_K*(S-u_K) + ps*qs - p_K*u_K)/d
    vmovsd  32(%rsp,%r8), %xmm7             # E_K = U_K[4]
    vmovsd  176(%rsp), %xmm8                # S
    vsubsd  %xmm3, %xmm8, %xmm8             # S - u_K
    vmulsd  %xmm8, %xmm7, %xmm7
    vmulsd  %xmm12, %xmm13, %xmm8           # ps*qs
    vaddsd  %xmm8, %xmm7, %xmm7
    vmulsd  %xmm3, %xmm11, %xmm8            # p_K*u_K
    vsubsd  %xmm8, %xmm7, %xmm7
    vdivsd  %xmm0, %xmm7, %xmm7             # Us4
    # F[0..3] = F_K + S*(Us - U_K)
    vunpcklpd %xmm4, %xmm2, %xmm2           # (Us0,Us1)
    vunpcklpd %xmm6, %xmm5, %xmm5           # (Us2,Us3)
    vinsertf128 $1, %xmm5, %ymm2, %ymm2     # Us vector
    vmovupd (%rsp,%r8), %ymm3               # U_K[0..3]
    vsubpd  %ymm3, %ymm2, %ymm2
    vbroadcastsd 176(%rsp), %ymm4           # S x4
    vmulpd  %ymm4, %ymm2, %ymm2
    vmovupd 80(%rsp,%r8), %ymm3             # F_K[0..3]
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r9,%r11)
    # F[4] = F_K[4] + S*(Us4 - U_K[4])
    vmovsd  112(%rsp,%r8), %xmm1            # F_K[4]
    vmovsd  32(%rsp,%r8), %xmm2             # U_K[4]
    vsubsd  %xmm2, %xmm7, %xmm7
    vmulsd  176(%rsp), %xmm7, %xmm7
    vaddsd  %xmm1, %xmm7, %xmm7
    vmovsd  %xmm7, 32(%r9,%r11)
    jmp     .Lnext

    # ================= output helpers =================
.Lcopy_FL:
    vmovupd 96(%rsp), %ymm0
    vmovupd %ymm0, (%r9,%r11)
    vmovsd  128(%rsp), %xmm0
    vmovsd  %xmm0, 32(%r9,%r11)
    jmp     .Lnext
.Lcopy_FR:
    vmovupd 136(%rsp), %ymm0
    vmovupd %ymm0, (%r9,%r11)
    vmovsd  168(%rsp), %xmm0
    vmovsd  %xmm0, 32(%r9,%r11)
    jmp     .Lnext
.Lzero_face:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovupd %ymm0, (%r9,%r11)
    vmovsd  %xmm0, 32(%r9,%r11)

.Lnext:
    incq    %r10
    cmpq    %rdi, %r10
    jle     .Lface_loop                     # f <= n

    vzeroupper
    addq    $192, %rsp
    popq    %rbx
    ret
    .size   spark_riemann, .-spark_riemann

    .section .rodata
    .p2align 3
.LC_one:
    .double 1.0
.LC_half:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
