.text
.globl scal
# void scal(long n, double a, double *x)
# rdi = n, xmm0 = a, rsi = x
scal:
    # Broadcast scalar a to both lanes of xmm1
    movsd %xmm0, %xmm1
    unpcklpd %xmm0, %xmm1       # xmm1 = {a, a}

    # Process pairs of doubles (SSE2)
.Lloop:
    cmpq $2, %rdi
    jl .Lremainder
    movupd (%rsi), %xmm2        # load 2 doubles
    mulpd %xmm1, %xmm2          # multiply by a
    movupd %xmm2, (%rsi)        # store back
    addq $16, %rsi
    subq $2, %rdi
    jmp .Lloop

    # Handle possible trailing single element
.Lremainder:
    testq $1, %rdi
    jz .Ldone
    movsd (%rsi), %xmm2
    mulsd %xmm0, %xmm2          # scalar multiply
    movsd %xmm2, (%rsi)

.Ldone:
    ret
