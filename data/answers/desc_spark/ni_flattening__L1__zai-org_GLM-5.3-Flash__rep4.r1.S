# void ni_flattening(long n, const double *q, double *flat)
#
# q: 7 doubles per cell (density, u, v, w, p, gamma, e), cells -2..n+1.
# flat[i] computed per spec from neighbouring cells of cell i.
#
# Register usage:
#   %r9  - pointer to q + 56*(i+2): start of 7-double block of cell i
#          p[i]  at  32(%r9)   p[i-1] at -24(%r9)   p[i+1] at 88(%r9)
#          p[i-2] at -80(%r9)  p[i+2] at 144(%r9)
#          gamma[i] at 40(%r9) u[i] at 8(%r9)      u[i+1] at 64(%r9)
#   %r10 - output pointer (flat)
#   %rcx - loop counter
#   %xmm0 - d1 / b
#   %xmm1 - d2 / t
#   %xmm2 - scratch (eps denominator, gamma*p, u[i+1])
#   %xmm3 - d1 / z
#   %xmm4 - a / f
#   %xmm5 - 1.0
#   %xmm6 - 0.0

    .section .rodata
    .align 16
.Labs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.Lone:
    .double 1.0
.Leps:
    .double 1e-99
.Lp85:
    .double 0.85
.Lp10:
    .double 0.10
.Lp75:
    .double 0.75
.Lp50:
    .double 0.50

    .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    # %rdi = n, %rsi = q, %rdx = flat
    test %rdi, %rdi
    jle .Ldone

    lea 112(%rsi), %r9          # r9 = q + 56*(0+2), block of cell i=0
    mov %rdx, %r10              # r10 = flat
    mov %rdi, %rcx              # counter = n

.Lloop:
    # d1 = |p[i+1] - p[i-1]|     -> xmm0 (copy in xmm3)
    movsd 88(%r9), %xmm0
    subsd -24(%r9), %xmm0
    andpd .Labs_mask(%rip), %xmm0
    movapd %xmm0, %xmm3

    # d2 = |p[i+2] - p[i-2]|     -> xmm1
    movsd 144(%r9), %xmm1
    subsd -80(%r9), %xmm1
    andpd .Labs_mask(%rip), %xmm1

    # b = d1 / max(d2, 1e-99)    -> xmm0
    movsd .Leps(%rip), %xmm2
    maxsd %xmm1, %xmm2
    divsd %xmm2, %xmm0

    # z = d1 / (gamma[i] * p[i]) -> xmm3
    movsd 40(%r9), %xmm2
    mulsd 32(%r9), %xmm2
    divsd %xmm2, %xmm3

    # a = max(0, min(1, (0.85 - b)/0.10)) -> xmm4
    movsd .Lp85(%rip), %xmm4
    subsd %xmm0, %xmm4
    divsd .Lp10(%rip), %xmm4
    movsd .Lone(%rip), %xmm5
    minsd %xmm5, %xmm4
    xorps %xmm6, %xmm6
    maxsd %xmm6, %xmm4

    # When u[i+1] < u[i]: f = max(a, min(1, (0.75 - z)/0.50)); else f = 1
    movsd 64(%r9), %xmm2        # u[i+1]
    comisd 8(%r9), %xmm2        # compare u[i+1] with u[i]
    jae .Lflat_one              # u[i+1] >= u[i] -> f = 1

    # t = max(0, min(1, (0.75 - z)/0.50)) -> xmm1
    movsd .Lp75(%rip), %xmm1
    subsd %xmm3, %xmm1
    divsd .Lp50(%rip), %xmm1
    minsd %xmm5, %xmm1
    maxsd %xmm6, %xmm1

    # f = max(a, t); flat = min(1, f)
    maxsd %xmm1, %xmm4
    minsd %xmm5, %xmm4
    jmp .Lstore

.Lflat_one:
    movsd %xmm5, %xmm4          # f = 1.0 (min(1,1) = 1)
    # fall through to store

.Lstore:
    movsd %xmm4, (%r10)
    add $56, %r9
    add $8, %r10
    dec %rcx
    jnz .Lloop

.Ldone:
    ret
    .size ni_flattening, . - ni_flattening
