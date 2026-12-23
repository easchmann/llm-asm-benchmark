# spark_shockdetect(long n, const double *q, double tiny, long *shock)
# System V: n in rdi, q in rsi, tiny in xmm0, shock in rdx.
#
# Per cell i (0 <= i < n):
#   c_j    = sqrt(gamma_j * p_j / max(rho_j, tau)),  tau = tiny
#   p_min  = min(p_{i-1}, p_i, p_{i+1})
#   c_min  = min(c_{i-1}, c_i, c_{i+1})
#   D_i    = 0.5 * (u_{i+1} - u_{i-1})
#   G_i    = |0.5 * (p_{i+1} - p_{i-1})|
#   shock_i = (G_i >= 0.5*p_min) && (D_i <= -0.1*c_min)
#
# Cell j state at q[7*(j+1)+v]: rho=0, u=8, vy=16, vz=24, p=32, gamma=40, e=48 bytes.

    .text
    .align 16
    .globl spark_shockdetect
    .type  spark_shockdetect, @function
spark_shockdetect:
    # rdi = n (loop counter), rsi = q cursor, rdx = shock cursor
    # r11 = constants pointer
    leaq   .Lconsts(%rip), %r11

    # xmm8: absolute-value mask (low lane)
    movabsq $0x7fffffffffffffff, %rax
    movq   %rax, %xmm8
    # xmm9: sign-flip mask (low lane), for negation
    movabsq $0x8000000000000000, %rax
    movq   %rax, %xmm9

.Lloop:
    # ---- 0.5 * p_min -> xmm1 ----
    movsd  32(%rsi), %xmm1        # p_{i-1}
    minsd  88(%rsi), %xmm1        # min with p_i
    minsd  144(%rsi), %xmm1       # min with p_{i+1}
    mulsd  8(%r11), %xmm1         # 0.5 * p_min

    # ---- c_{i-1} -> xmm2 ----
    movsd  0(%rsi), %xmm7         # rho_{i-1}
    maxsd  %xmm0, %xmm7           # max(rho, tiny)
    movsd  40(%rsi), %xmm2        # gamma_{i-1}
    mulsd  32(%rsi), %xmm2        # gamma * p
    divsd  %xmm7, %xmm2
    sqrtsd %xmm2, %xmm2

    # ---- c_i -> xmm3 ----
    movsd  56(%rsi), %xmm7        # rho_i
    maxsd  %xmm0, %xmm7
    movsd  96(%rsi), %xmm3        # gamma_i
    mulsd  88(%rsi), %xmm3
    divsd  %xmm7, %xmm3
    sqrtsd %xmm3, %xmm3

    # ---- c_{i+1} -> xmm4 ----
    movsd  112(%rsi), %xmm7       # rho_{i+1}
    maxsd  %xmm0, %xmm7
    movsd  152(%rsi), %xmm4       # gamma_{i+1}
    mulsd  144(%rsi), %xmm4
    divsd  %xmm7, %xmm4
    sqrtsd %xmm4, %xmm4

    # ---- c_min -> xmm2, then -0.1 * c_min ----
    minsd  %xmm3, %xmm2
    minsd  %xmm4, %xmm2
    mulsd  (%r11), %xmm2          # 0.1 * c_min
    xorps  %xmm9, %xmm2           # -0.1 * c_min (negation is exact)

    # ---- D = 0.5 * (u_{i+1} - u_{i-1}) -> xmm5 ----
    movsd  120(%rsi), %xmm5       # u_{i+1}
    subsd  8(%rsi), %xmm5         # - u_{i-1}
    mulsd  8(%r11), %xmm5         # * 0.5

    # ---- G = |0.5 * (p_{i+1} - p_{i-1})| -> xmm6 ----
    movsd  144(%rsi), %xmm6       # p_{i+1}
    subsd  32(%rsi), %xmm6        # - p_{i-1}
    andpd  %xmm8, %xmm6           # fabs
    mulsd  8(%r11), %xmm6         # * 0.5

    # ---- condition 1: G >= 0.5 * p_min ----
    comisd %xmm1, %xmm6           # compare G against 0.5*p_min
    setae  %al                    # al = (G >= 0.5*p_min)

    # ---- condition 2: D <= -0.1 * c_min ----
    comisd %xmm2, %xmm5           # compare D against -0.1*c_min
    setbe  %cl                    # cl = (D <= -0.1*c_min)

    andb   %cl, %al
    movzbl %al, %eax              # rax = 0 or 1
    movq   %rax, (%rdx)           # shock[i] = result

    addq   $56, %rsi              # next cell (7 doubles)
    addq   $8, %rdx               # next shock element
    decq   %rdi
    jnz    .Lloop

    ret
    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 16
.Lconsts:
    .double 0.1                   # (%r11): 0.1
    .double 0.5                   # 8(%r11): 0.5
