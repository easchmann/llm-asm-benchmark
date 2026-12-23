# spark_shockdetect(long n, const double *q, double tiny, long *shock)
# Shock detector per the spec:
#   cell j state at q[7*(j+1)+v], v in {0=rho,1=u,2=v_y,3=v_z,4=p,5=gamma,6=e}
#   c_j = sqrt(gamma_j * p_j / max(rho_j, tau)), tau = tiny
#   For i in [0,n): p_min = min(p_{i-1},p_i,p_{i+1}); c_min = min(c_{i-1},c_i,c_{i+1})
#   D_i = 0.5*(u_{i+1}-u_{i-1}); G_i = |0.5*(p_{i+1}-p_{i-1})|
#   shock_i = (G_i >= 0.5*p_min) && (D_i <= -0.1*c_min)

    .text
    .align 16
    .globl spark_shockdetect
    .type  spark_shockdetect, @function
spark_shockdetect:
    # rdi = n, rsi = q, xmm0 = tiny, rdx = shock (long*)
    movq   %rsi, %r8              # r8 = cursor: base of cell i-1 at byte offset 56*i
    movq   %rdi, %r9              # loop counter = n
    leaq   .Lconsts(%rip), %r10   # r10 -> {0.1, 0.5}

    # Build absolute-value mask in xmm8: low lane = 0x7fffffffffffffff, high lane = 0
    movabsq $0x7fffffffffffffff, %rax
    movq   %rax, %xmm8

.Lloop:
    # ---- p_min = min(p_{i-1}, p_i, p_{i+1}) -> xmm1 ----
    movsd  32(%r8), %xmm1         # p_{i-1}
    movsd  88(%r8), %xmm2         # p_i
    minsd  %xmm2, %xmm1
    movsd  144(%r8), %xmm2        # p_{i+1}
    minsd  %xmm2, %xmm1
    mulsd  8(%r10), %xmm1         # xmm1 = 0.5 * p_min

    # ---- c_{i-1} -> xmm2 ----
    movsd  0(%r8), %xmm7          # rho_{i-1}
    maxsd  %xmm0, %xmm7           # max(rho, tau)
    movsd  40(%r8), %xmm2         # gamma_{i-1}
    mulsd  32(%r8), %xmm2         # gamma * p
    divsd  %xmm7, %xmm2           # / max(rho, tau)
    sqrtsd %xmm2, %xmm2

    # ---- c_i -> xmm3 ----
    movsd  56(%r8), %xmm7         # rho_i
    maxsd  %xmm0, %xmm7
    movsd  96(%r8), %xmm3         # gamma_i
    mulsd  88(%r8), %xmm3
    divsd  %xmm7, %xmm3
    sqrtsd %xmm3, %xmm3

    # ---- c_{i+1} -> xmm4 ----
    movsd  112(%r8), %xmm7        # rho_{i+1}
    maxsd  %xmm0, %xmm7
    movsd  152(%r8), %xmm4        # gamma_{i+1}
    mulsd  144(%r8), %xmm4
    divsd  %xmm7, %xmm4
    sqrtsd %xmm4, %xmm4

    # ---- c_min -> xmm2 ----
    minsd  %xmm3, %xmm2
    minsd  %xmm4, %xmm2

    # ---- D = 0.5 * (u_{i+1} - u_{i-1}) -> xmm5 ----
    movsd  120(%r8), %xmm5        # u_{i+1}
    subsd  8(%r8), %xmm5          # - u_{i-1}
    mulsd  8(%r10), %xmm5         # * 0.5

    # ---- G = |0.5 * (p_{i+1} - p_{i-1})| -> xmm6 ----
    movsd  144(%r8), %xmm6        # p_{i+1}
    subsd  32(%r8), %xmm6         # - p_{i-1}
    andpd  %xmm8, %xmm6           # |dp|
    mulsd  8(%r10), %xmm6         # * 0.5

    # ---- condition 1: G >= 0.5*p_min ----
    comisd %xmm1, %xmm6           # compare xmm6 (G) with xmm1 (0.5*p_min)
    setae  %al                    # al = (G >= 0.5*p_min)

    # ---- condition 2: D <= -0.1*c_min  <=>  D + 0.1*c_min <= 0 ----
    mulsd  (%r10), %xmm2          # xmm2 = 0.1 * c_min
    addsd  %xmm2, %xmm5           # xmm5 = D + 0.1*c_min
    xorpd  %xmm7, %xmm7           # xmm7 = +0.0
    comisd %xmm7, %xmm5           # compare xmm5 with 0
    setbe  %dl                    # dl = (D + 0.1*c_min <= 0)
    andb   %dl, %al

    # ---- store long result (0 or 1) ----
    movzbl %al, %eax              # zero-extend, clears upper bits
    movq   %rax, (%rdx)

    addq   $56, %r8               # advance one cell (7 doubles)
    addq   $8, %rdx               # next shock element
    decq   %r9
    jnz    .Lloop

    ret
    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 16
.Lconsts:
    .double 0.1                   # (%r10): 0.1
    .double 0.5                   # 8(%r10): 0.5
