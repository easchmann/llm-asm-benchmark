# spark_shockdetect.S
#
# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
#
# System V argument registers:
#   rdi = n, rsi = q, xmm0 = tiny (tau), rdx = shock
# (integer arguments are assigned rdi, rsi, rdx, rcx... in order regardless
#  of the interleaved SSE argument, so shock is in rdx, not rcx)
#
# q layout: cell j (j from -1 to n) state at q + 7*(j+1) doubles:
#   +0 rho, +1 u (x-vel), +2 v, +3 w, +4 p, +5 gamma, +6 e
#
# For cell i (0 <= i < n):
#   c_j   = sqrt(gamma_j * p_j / max(rho_j, tau))
#   p_min = min(p_{i-1}, p_i, p_{i+1})
#   c_min = min(c_{i-1}, c_i, c_{i+1})
#   D     = 0.5*(u_{i+1} - u_{i-1})
#   G     = |0.5*(p_{i+1} - p_{i-1})|
#   shock_i = (G >= 0.5*p_min) && (D <= -0.1*c_min) ? 1 : 0

    .section .rodata
    .align 16
.Lc_half:                       # 0.5
    .double 0.5
.Lc_negtenth:                   # -0.1
    .double -0.1
.Lc_absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .text
    .globl spark_shockdetect
    .type  spark_shockdetect, @function
spark_shockdetect:
    test  %rdi, %rdi
    jle   .Ldone

    mov   %rdx, %r9                      # running shock pointer
    mov   %rsi, %r8                      # running q pointer (base of cell i-1 = q + 56*i)
    movsd .Lc_half(%rip), %xmm12         # 0.5
    movsd .Lc_negtenth(%rip), %xmm11     # -0.1

.Lloop:
    # byte offsets from r8 (= q + 56*i):
    #   cell i-1: rho +0,  u +8,   p +32,  gamma +40
    #   cell i  : rho +56, u +64,  p +88,  gamma +96
    #   cell i+1: rho +112,u +120, p +144, gamma +152

    # c_{i-1} = sqrt(gamma*p / max(rho, tau))
    movsd 40(%r8),  %xmm1                # gamma_{i-1}
    mulsd 32(%r8),  %xmm1                # gamma*p
    movsd 0(%r8),   %xmm2                # rho_{i-1}
    maxsd %xmm0,    %xmm2                # max(rho, tau)
    divsd %xmm2,    %xmm1
    sqrtsd %xmm1,   %xmm1                # c_{i-1}

    # c_i
    movsd 96(%r8),  %xmm3
    mulsd 88(%r8),  %xmm3
    movsd 56(%r8),  %xmm4
    maxsd %xmm0,    %xmm4
    divsd %xmm4,    %xmm3
    sqrtsd %xmm3,   %xmm3                # c_i

    # p_min = min(p_{i-1}, p_i, p_{i+1})
    movsd 32(%r8),  %xmm5
    minsd 88(%r8),  %xmm5
    minsd 144(%r8), %xmm5                # p_min

    # c_{i+1}
    movsd 152(%r8), %xmm6
    mulsd 144(%r8), %xmm6
    movsd 112(%r8), %xmm7
    maxsd %xmm0,    %xmm7
    divsd %xmm7,    %xmm6
    sqrtsd %xmm6,   %xmm6                # c_{i+1}

    # c_min = min(c_{i-1}, c_i, c_{i+1})
    minsd %xmm3,    %xmm1
    minsd %xmm6,    %xmm1                # c_min

    # D = 0.5*(u_{i+1} - u_{i-1})
    movsd 120(%r8), %xmm9
    subsd 8(%r8),   %xmm9
    mulsd %xmm12,   %xmm9                # D

    # G = |0.5*(p_{i+1} - p_{i-1})|
    movsd 144(%r8), %xmm10
    subsd 32(%r8),  %xmm10
    mulsd %xmm12,   %xmm10
    andpd .Lc_absmask(%rip), %xmm10      # |G|

    # thresholds
    mulsd %xmm12,   %xmm5                # 0.5 * p_min
    mulsd %xmm11,   %xmm1                # -0.1 * c_min

    # condition 1: G >= 0.5*p_min
    comisd %xmm5,   %xmm10               # compare xmm10 (G) with xmm5 (0.5*p_min)
    setae  %al

    # condition 2: D <= -0.1*c_min
    comisd %xmm1,   %xmm9                # compare xmm9 (D) with xmm1 (-0.1*c_min)
    setbe  %r10b

    movzx %al,      %eax
    movzx %r10b,    %r10d
    and   %r10d,    %eax                 # 0 or 1
    mov   %rax,     (%r9)                # shock[i]

    add   $56, %r8
    add   $8,  %r9
    dec   %rdi
    jne   .Lloop

.Ldone:
    ret
    .size spark_shockdetect, .-spark_shockdetect
