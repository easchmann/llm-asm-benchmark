# void scal(long n, double a, double *x)
# Multiply every element of x[0..n-1] by a, in place.
#
# Previous version used vbroadcastsd (an AVX2 instruction) and AVX
# ymm registers; on a machine without AVX2/without enabled AVX state
# this faulted. This version is pure SSE2 (guaranteed on x86-64),
# uses only unaligned-safe accesses, and is fully self-contained.
#
# System V AMD64 calling convention:
#   rdi  = n (at least 1)
#   xmm0 = a
#   rdx  = x (n doubles, in place)

    .text
    .globl  scal
    .type   scal, @function
scal:
    # Duplicate the scalar a into both lanes of xmm0: [a, a]  (SSE2)
    unpcklpd %xmm0, %xmm0

    # Number of elements handled by the vector loop: n2 = n & ~1
    movq    %rdi, %r8
    andq    $-2,  %r8

    # Pointer to the start of the remainder (elements after n2 pairs)
    leaq    (%rdx,%r8,8), %r9

    # Remainder count: rem = n - n2
    subq    %r8,  %rdi

    # Main vector loop: 2 doubles per iteration (unaligned loads/stores)
    testq   %r8,  %r8
    je      .Ltail
.Lloop:
    movupd  (%rdx), %xmm1
    mulpd   %xmm0,  %xmm1
    movupd  %xmm1,  (%rdx)
    addq    $16,    %rdx
    subq    $2,     %r8
    jne     .Lloop

.Ltail:
    # Scalar loop for the remaining n % 2 elements (rem in rdi, ptr in r9)
    testq   %rdi, %rdi
    je      .Ldone
.Ltailloop:
    movsd   (%r9),  %xmm1
    mulsd   %xmm0,  %xmm1
    movsd   %xmm1,  (%r9)
    addq    $8,     %r9
    subq    $1,     %rdi
    jne     .Ltailloop

.Ldone:
    ret
    .size   scal, .-scal
