# void scal(long n, double a, double *x)
# Multiply every element of x[0..n-1] by a, in place.
# Uses AVX for the main vector loop, SSE2 for the scalar tail.
    .text
    .globl scal
    .type  scal, @function
scal:
    # rdi = n, xmm0 = a, rdx = x (System V AMD64)
    # Broadcast a into all 4 lanes of ymm0.
    vbroadcastsd %xmm0, %ymm0

    # Number of elements handled by the vector loop: n4 = n & ~3
    movq   %rdi, %r8
    andq   $~3,  %r8

    # Pointer to the start of the remainder (first n % 4 elements skipped)
    leaq   (%rdx,%r8,8), %r9

    # Remainder count: rem = n - n4
    subq   %r8,  %rdi

    # Main vector loop: 4 doubles per iteration (unaligned loads/stores)
    testq  %r8,  %r8
    je     .Ltail
.Lloop:
    vmovupd (%rdx), %ymm1
    vmulpd  %ymm0,  %ymm1, %ymm1
    vmovupd %ymm1,  (%rdx)
    addq    $32,    %rdx
    subq    $4,     %r8
    jne     .Lloop

.Ltail:
    # Scalar loop for the remaining n % 4 elements (rem in rdi, ptr in r9)
    testq  %rdi, %rdi
    je     .Ldone
.Ltailloop:
    movsd  (%r9),  %xmm1
    mulsd  %xmm0,  %xmm1      # low lane of ymm0 still holds a
    movsd  %xmm1,  (%r9)
    addq   $8,     %r9
    subq   $1,     %rdi
    jne    .Ltailloop

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal
