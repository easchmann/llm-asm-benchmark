# spark_riemann — approximate Riemann solver (HLLE / HLLC)
# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny, double *flux)
# System V ABI: n=%rdi, qm=%rsi, qp=%rdx, shock=%rcx, hybrid=%r8,
#               tiny=%xmm0, flux=%r9
    .text
    .globl spark_riemann
    .type  spark_riemann, @function

# ---- stack frame layout (offsets from %rsp) ----
#   0   : F_L[5]        40  : F_R[5]
#   80  : U_L[5]        120 : U_R[5]
#   160 : E_L           168 : E_R
#   176 : SL            184 : SR
#   192 : qs            200 : ps

# macro: compute F and U of one side into the stack arrays
.macro SIDE p, Fb, Ub, Eoff
    movsd  (\p), %xmm0            # rho
    movsd  8(\p), %xmm1           # u
    movsd  16(\p), %xmm2          # v
    movsd  24(\p), %xmm3          # w
    movsd  32(\p), %xmm4          # p
    movsd  \Eoff(%rsp), %xmm5     # E
    movapd %xmm0, %xmm6
    mulsd  %xmm1, %xmm6           # rho*u
    movsd  %xmm6, \Fb(%rsp)       # F0
    movsd  %xmm6, \Ub+8(%rsp)     # U1
    movsd  %xmm0, \Ub(%rsp)       # U0
    movapd %xmm0, %xmm7
    mulsd  %xmm2, %xmm7           # rho*v
    movsd  %xmm7, \Ub+16(%rsp)    # U2
    movapd %xmm0, %xmm8
    mulsd  %xmm3, %xmm8           # rho*w
    movsd  %xmm8, \Ub+24(%rsp)    # U3
    movsd  %xmm5, \Ub+32(%rsp)    # U4
    movapd %xmm6, %xmm9
    mulsd  %xmm1, %xmm9
    addsd  %xmm4, %xmm9
    movsd  %xmm9, \Fb+8(%rsp)     # F1
    movapd %xmm7, %xmm9
    mulsd  %xmm1, %xmm9
    movsd  %xmm9, \Fb+16(%rsp)    # F2
    movapd %xmm8, %xmm9
    mulsd  %xmm1, %xmm9
    movsd  %xmm9, \Fb+24(%rsp)    # F3
    movapd %xmm5, %xmm9
    addsd  %xmm4, %xmm9
    mulsd  %xmm1, %xmm9
    movsd  %xmm9, \Fb+32(%rsp)    # F4
.endm

# macro: finish HLLC for chosen side \sp (state pointer), F base \Fb,
#        S stored at \Smem, E of side stored at \Eoff; writes 5 fluxes to (%r9)
.macro HLLC_FIN sp, Fb, Smem, Eoff
    movsd  \Smem(%rsp), %xmm0     # S
    movsd  192(%rsp), %xmm1       # qs
    movapd %xmm0, %xmm2
    subsd  %xmm1, %xmm2           # d = S - qs
    movsd  (\sp), %xmm3           # rho_K
    movsd  8(\sp), %xmm4          # u_K
    movapd %xmm0, %xmm5
    subsd  %xmm4, %xmm5           # S - u_K
    mulsd  %xmm3, %xmm5
    divsd  %xmm2, %xmm5           # t = rho_K*(S-u_K)/d
    movapd %xmm5, %xmm6
    subsd  %xmm3, %xmm6           # dt = t - rho_K
    # F0 = F0K + S*dt
    movapd %xmm6, %xmm13
    mulsd  %xmm0, %xmm13
    addsd  \Fb(%rsp), %xmm13
    movsd  %xmm13, (%r9)
    # F1 = F1K + S*t*qs - S*U1K   (U1K = rho_K*u_K = F0K)
    movapd %xmm5, %xmm10
    mulsd  %xmm0, %xmm10          # S*t
    movapd %xmm10, %xmm11
    mulsd  192(%rsp), %xmm11      # S*t*qs
    addsd  \Fb+8(%rsp), %xmm11
    movapd %xmm0, %xmm12
    mulsd  \Fb(%rsp), %xmm12      # S*U1K
    subsd  %xmm12, %xmm11
    movsd  %xmm11, 8(%r9)
    # F2 = F2K + S*vK*dt
    movsd  16(\sp), %xmm7
    mulsd  %xmm0, %xmm7
    mulsd  %xmm6, %xmm7
    addsd  \Fb+16(%rsp), %xmm7
    movsd  %xmm7, 16(%r9)
    # F3 = F3K + S*wK*dt
    movsd  24(\sp), %xmm8
    mulsd  %xmm0, %xmm8
    mulsd  %xmm6, %xmm8
    addsd  \Fb+24(%rsp), %xmm8
    movsd  %xmm8, 24(%r9)
    # F4 = F4K + S*((E*(S-uK) + ps*qs - pK*uK)/d) - S*E
    movapd %xmm0, %xmm9
    subsd  %xmm4, %xmm9
    mulsd  \Eoff(%rsp), %xmm9
    movsd  200(%rsp), %xmm10
    mulsd  192(%rsp), %xmm10      # ps*qs
    addsd  %xmm10, %xmm9
    movsd  32(\sp), %xmm11
    mulsd  %xmm4, %xmm11          # pK*uK
    subsd  %xmm11, %xmm9
    divsd  %xmm2, %xmm9
    mulsd  %xmm0, %xmm9
    addsd  \Fb+32(%rsp), %xmm9
    movsd  \Eoff(%rsp), %xmm12
    mulsd  %xmm0, %xmm12          # S*E
    subsd  %xmm12, %xmm9
    movsd  %xmm9, 32(%r9)
.endm

spark_riemann:
    sub    $248, %rsp
    movapd %xmm0, %xmm15
    unpcklpd %xmm15, %xmm15       # xmm15 = {tiny, tiny}
    lea    1(%rdi), %rdi          # face counter = n+1
    lea    56(%rsi), %rsi         # qm of cell 0 (right state of face 0)
    jmp    .Lloop

.Lzeroflux:
    pxor   %xmm0, %xmm0
    movups %xmm0, (%r9)
    movups %xmm0, 16(%r9)
    movsd  %xmm0, 32(%r9)
    jmp    .Ladvance

.Lloop:
    # --- tiny filter: rho/p in (0, tiny) on either side -> zero flux ---
    movsd  (%rdx), %xmm0
    movhpd 32(%rdx), %xmm0        # {rho_L, p_L}
    movsd  (%rsi), %xmm1
    movhpd 32(%rsi), %xmm1        # {rho_R, p_R}
    movapd %xmm0, %xmm2
    cmpltpd %xmm15, %xmm2         # {rho_L, p_L} < tiny
    movapd %xmm1, %xmm3
    cmpltpd %xmm15, %xmm3         # {rho_R, p_R} < tiny
    pxor   %xmm4, %xmm4
    movapd %xmm0, %xmm5
    cmpnlepd %xmm4, %xmm5         # {rho_L, p_L} > 0
    movapd %xmm1, %xmm6
    cmpnlepd %xmm4, %xmm6         # {rho_R, p_R} > 0
    andpd  %xmm5, %xmm2
    andpd  %xmm6, %xmm3
    movmskpd %xmm2, %eax
    movmskpd %xmm3, %r10d
    or     %r10d, %eax
    jnz    .Lzeroflux

    # --- sound speeds ---
    movsd  40(%rdx), %xmm0        # gamma_L
    mulsd  32(%rdx), %xmm0        # gamma_L*p_L
    divsd  (%rdx), %xmm0          # /rho_L
    sqrtsd %xmm0, %xmm0           # c_L
    movsd  40(%rsi), %xmm1
    mulsd  32(%rsi), %xmm1
    divsd  (%rsi), %xmm1
    sqrtsd %xmm1, %xmm1           # c_R

    # --- SL, SR ---
    movsd  8(%rdx), %xmm2         # u_L
    movsd  8(%rsi), %xmm3         # u_R
    movapd %xmm2, %xmm4
    subsd  %xmm0, %xmm4           # u_L - c_L
    movapd %xmm3, %xmm5
    subsd  %xmm1, %xmm5           # u_R - c_R
    minsd  %xmm5, %xmm4           # SL
    movsd  %xmm4, 176(%rsp)
    movapd %xmm2, %xmm5
    addsd  %xmm0, %xmm5           # u_L + c_L
    movapd %xmm3, %xmm6
    addsd  %xmm1, %xmm6           # u_R + c_R
    maxsd  %xmm6, %xmm5           # SR
    movsd  %xmm5, 184(%rsp)

    # --- total energies ---
    movsd  8(%rdx), %xmm4
    mulsd  %xmm4, %xmm4
    movsd  16(%rdx), %xmm5
    mulsd  %xmm5, %xmm5
    addsd  %xmm5, %xmm4
    movsd  24(%rdx), %xmm5
    mulsd  %xmm5, %xmm5
    addsd  %xmm5, %xmm4
    mulsd  (%rdx), %xmm4
    mulsd  .Lhalf(%rip), %xmm4
    addsd  48(%rdx), %xmm4
    movsd  %xmm4, 160(%rsp)       # E_L
    movsd  8(%rsi), %xmm4
    mulsd  %xmm4, %xmm4
    movsd  16(%rsi), %xmm5
    mulsd  %xmm5, %xmm5
    addsd  %xmm5, %xmm4
    movsd  24(%rsi), %xmm5
    mulsd  %xmm5, %xmm5
    addsd  %xmm5, %xmm4
    mulsd  (%rsi), %xmm4
    mulsd  .Lhalf(%rip), %xmm4
    addsd  48(%rsi), %xmm4
    movsd  %xmm4, 168(%rsp)       # E_R

    # --- F and U for both sides ---
    SIDE %rdx, 0, 80, 160
    SIDE %rsi, 40, 120, 168

    # --- scheme selection ---
    test   %r8, %r8
    jz     .Lhllc
    mov    (%rcx), %rax
    or     8(%rcx), %rax
    jz     .Lhllc

    # ================= HLLE =================
    movsd  176(%rsp), %xmm0       # SL
    movsd  184(%rsp), %xmm1       # SR
    pxor   %xmm2, %xmm2
    comisd %xmm2, %xmm0           # SL vs 0
    ja     .LcopyFL               # SL > 0 -> F_L
    comisd %xmm1, %xmm2           # 0 vs SR
    ja     .LcopyFR               # SR < 0 -> F_R
    movapd %xmm1, %xmm3
    mulsd  %xmm0, %xmm3           # m = SR*SL
    movapd %xmm1, %xmm4
    subsd  %xmm0, %xmm4           # denom = SR - SL
    xor    %eax, %eax
.Lhlle_loop:
    movsd  (%rsp,%rax), %xmm5     # F_L[i]
    mulsd  %xmm1, %xmm5           # SR*F_L
    movsd  40(%rsp,%rax), %xmm6   # F_R[i]
    mulsd  %xmm0, %xmm6           # SL*F_R
    subsd  %xmm6, %xmm5
    movsd  120(%rsp,%rax), %xmm6  # U_R[i]
    subsd  80(%rsp,%rax), %xmm6   # U_R - U_L
    mulsd  %xmm3, %xmm6
    addsd  %xmm6, %xmm5
    divsd  %xmm4, %xmm5
    movsd  %xmm5, (%r9,%rax)
    add    $8, %rax
    cmp    $40, %rax
    jb     .Lhlle_loop
    jmp    .Ladvance

.LcopyFL:
    xor    %eax, %eax
.Lcfl:
    movsd  (%rsp,%rax), %xmm0
    movsd  %xmm0, (%r9,%rax)
    add    $8, %rax
    cmp    $40, %rax
    jb     .Lcfl
    jmp    .Ladvance

.LcopyFR:
    xor    %eax, %eax
.Lcfr:
    movsd  40(%rsp,%rax), %xmm0
    movsd  %xmm0, (%r9,%rax)
    add    $8, %rax
    cmp    $40, %rax
    jb    .Lcfr
    jmp    .Ladvance

    # ================= HLLC =================
.Lhllc:
    movsd  176(%rsp), %xmm0       # SL
    pxor   %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae    .LcopyFL               # SL >= 0 -> F_L
    # qs = (rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L) + p_L - p_R)
    #      / (rho_R*(SR-u_R) - rho_L*(SL-u_L))
    movsd  184(%rsp), %xmm1       # SR
    movsd  (%rsi), %xmm2          # rho_R
    movsd  8(%rsi), %xmm3         # u_R
    movapd %xmm1, %xmm4
    subsd  %xmm3, %xmm4           # SR - u_R
    movapd %xmm2, %xmm6
    mulsd  %xmm4, %xmm6           # rho_R*(SR-u_R)
    movapd %xmm6, %xmm7
    mulsd  %xmm3, %xmm7           # rho_R*u_R*(SR-u_R)
    movsd  (%rdx), %xmm8          # rho_L
    movsd  8(%rdx), %xmm3         # u_L
    movapd %xmm0, %xmm9
    subsd  %xmm3, %xmm9           # SL - u_L
    movapd %xmm8, %xmm10
    mulsd  %xmm9, %xmm10          # rho_L*(SL-u_L)
    movapd %xmm10, %xmm11
    mulsd  %xmm3, %xmm11          # rho_L*u_L*(SL-u_L)
    subsd  %xmm11, %xmm7
    addsd  32(%rdx), %xmm7        # + p_L
    subsd  32(%rsi), %xmm7        # - p_R
    subsd  %xmm10, %xmm6          # denominator
    divsd  %xmm6, %xmm7           # qs
    movsd  %xmm7, 192(%rsp)
    # ps = rho_L*(SL-u_L)*(qs-u_L) + p_L
    subsd  %xmm3, %xmm7           # qs - u_L
    mulsd  %xmm7, %xmm10
    addsd  32(%rdx), %xmm10
    movsd  %xmm10, 200(%rsp)
    # choose star side
    pxor   %xmm1, %xmm1
    movsd  192(%rsp), %xmm2       # qs
    comisd %xmm1, %xmm2
    jae    .Lhllc_L               # qs >= 0 -> left star state
    movsd  184(%rsp), %xmm3       # SR
    comisd %xmm1, %xmm3
    jae    .Lhllc_R               # SR >= 0 -> right star state
    jmp    .LcopyFR               # else F_R

.Lhllc_L:
    HLLC_FIN %rdx, 0, 176, 160
    jmp    .Ladvance
.Lhllc_R:
    HLLC_FIN %rsi, 40, 184, 168
    jmp    .Ladvance

.Ladvance:
    add    $56, %rsi
    add    $56, %rdx
    add    $8, %rcx
    add    $40, %r9
    dec    %rdi
    jnz    .Lloop
    add    $248, %rsp
    ret

.Lend:
    .size spark_riemann, .Lend-spark_riemann

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5
