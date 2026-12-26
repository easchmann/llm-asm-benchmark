# double dot(long n, const double *x, const double *y)
# System V AMD64: n -> rdi, x -> rsi, y -> rdx, return in xmm0
#
# Performed strictly sequentially, in exactly the order the specification
# describes: s starts at 0 and accumulates s = s + x[i]*y[i] element by
# element using separate multiply and add (no FMA, no vector reduction).
# Reordering the additions changes the result on ill-conditioned data,
# so no vectorized accumulation is used here.

    .text
    .globl dot
    .type dot, @function
dot:
    # s = 0.0 (xorpd clears xmm0, and being non-VEX it leaves no dirty
    # upper YMM state to worry about)
    xorpd   %xmm0, %xmm0

    # Loop over all n elements, one at a time, in order.
.Lloop:
    movsd   (%rsi), %xmm1           # x[i]
    mulsd   (%rdx), %xmm1           # x[i] * y[i]
    addsd   %xmm1, %xmm0            # s += product
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .Lloop

    ret

    .size dot, .-dot
