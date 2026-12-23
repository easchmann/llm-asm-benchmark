# spark_shockdetect(long n, const double *q, double tiny, long *shock)
# GNU assembler, AT&T syntax, x86-64 System V
#
# q layout (7 doubles per cell, cell j value v at q[7*(j+1)+v]):
#   0: density   1: x-velocity  2: y-velocity  3: z-velocity
#   4: pressure  5: gamma       6: internal energy per unit volume
#
# For each cell i in [0,n):
#   c_j   = sqrt(gamma_j * p_j / max(rho_j, tiny))
#   p_min = min(p_{i-1}, p_i, p_{i+1})
#   c_min = min(c_{i-1}, c_i, c_{i+1})
#   D_i   = 0.5*(u_{i+1} - u_{i-1})
#   G_i   = |0.5*(p_{i+1} - p_{i-1})|
#   shock[i] = (G_i >= 0.5*p_min) && (D_i <= -0.1*c_min) ? 1 : 0

    .text
    .globl spark_shockdetect
    .type  spark_shockdetect, @function
spark_shockdetect:
    # rdi = n, rsi = q (pointer to cell i-1 data), xmm0 = tiny, rdx = shock
    testq %rdi, %rdi
    jle   .Ldone

    movapd %xmm0, %xmm15            # xmm15 = tau (tiny)
    movsd  .Lhalf(%rip), %xmm12     # 0.5
    movsd  .Lneg01(%rip), %xmm13    # -0.1
    movapd .Labs(%rip), %xmm14      # abs mask
    movq   %rdi, %r8                # loop counter = n

.Lloop:
    # ---- cell i-1 (rsi + 0) ----
    movsd  0(%rsi), %xmm0           # rho_{i-1}
    movsd  32(%rsi), %xmm9          # p_{i-1}
    movsd  40(%rsi), %xmm2          # gamma_{i-1}
    movapd %xmm9, %xmm4
    mulsd  %xmm2, %xmm4             # gamma * p
    maxsd  %xmm15, %xmm0            # max(rho, tau)
    divsd  %xmm0, %xmm4             # gamma*p/rho'
    sqrtsd %xmm4, %xmm4             # c_{i-1}

    # ---- cell i (rsi + 56) ----
    movsd  56(%rsi), %xmm0          # rho_i
    movsd  88(%rsi), %xmm10         # p_i
    movsd  96(%rsi), %xmm2          # gamma_i
    movapd %xmm10, %xmm5
    mulsd  %xmm2, %xmm5
    maxsd  %xmm15, %xmm0
    divsd  %xmm0, %xmm5
    sqrtsd %xmm5, %xmm5             # c_i

    # ---- cell i+1 (rsi + 112) ----
    movsd  112(%rsi), %xmm0         # rho_{i+1}
    movsd  144(%rsi), %xmm11        # p_{i+1}
    movsd  152(%rsi), %xmm2         # gamma_{i+1}
    movapd %xmm11, %xmm6
    mulsd  %xmm2, %xmm6
    maxsd  %xmm15, %xmm0
    divsd  %xmm0, %xmm6
    sqrtsd %xmm6, %xmm6             # c_{i+1}

    # ---- minima ----
    minsd  %xmm5, %xmm4             # min(c_{i-1}, c_i)
    minsd  %xmm6, %xmm4             # c_min
    minsd  %xmm10, %xmm9            # min(p_{i-1}, p_i)
    minsd  %xmm11, %xmm9            # p_min

    # ---- D_i = 0.5*(u_{i+1} - u_{i-1}) ----
    movsd  120(%rsi), %xmm7         # u_{i+1}
    subsd  8(%rsi), %xmm7           # u_{i+1} - u_{i-1}
    mulsd  %xmm12, %xmm7            # D_i

    # ---- G_i = |0.5*(p_{i+1} - p_{i-1})| ----
    movsd  144(%rsi), %xmm8         # p_{i+1}
    subsd  32(%rsi), %xmm8          # p_{i+1} - p_{i-1}
    mulsd  %xmm12, %xmm8            # *0.5
    andpd  %xmm14, %xmm8            # |G_i|

    # ---- condition 1: G_i >= 0.5*p_min  <=>  0.5*p_min <= G_i ----
    mulsd  %xmm12, %xmm9            # 0.5 * p_min
    cmplesd %xmm8, %xmm9            # mask1 = (0.5*p_min <= G_i)

    # ---- condition 2: D_i <= -0.1*c_min ----
    mulsd  %xmm13, %xmm4            # -0.1 * c_min
    cmplesd %xmm4, %xmm7            # mask2 = (D_i <= -0.1*c_min)

    # ---- combine and store ----
    andpd  %xmm9, %xmm7             # both true -> lane0 all ones
    movmskpd %xmm7, %eax
    andl   $1, %eax                 # 0 or 1
    movq   %rax, (%rdx)             # shock[i] = result

    addq   $56, %rsi                # advance to next triple (q + 56*(i+1))
    addq   $8, %rdx                 # advance shock pointer
    decq   %r8
    jne    .Lloop

.Ldone:
    ret
    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 16
.Lhalf:
    .double 0.5, 0.5
.Lneg01:
    .double -0.1, -0.1
.Labs:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
