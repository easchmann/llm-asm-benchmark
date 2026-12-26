# void scal(long n, double a, double *x)
# Multiply every element of x[0..n-1] by a, in place.
#
# System V AMD64 calling convention:
#   Arguments are classified and assigned in order by class:
#   n -> first INTEGER argument      -> rdi
#   a -> first SSE argument          -> xmm0 (low double)
#   x -> second INTEGER argument     -> rsi
#   (SSE arguments do not consume integer registers, so x is in rsi,
#    NOT rdx.)
#
# Note: shufpd $0, %xmm0, %xmm0 leaves both lanes of xmm0 holding the
# scalar a, since both source lanes come from the same register.

    .text
    .globl scal
    .type  scal, @function
scal:
    # Local copy of the pointer (x is in %rsi).
    movq    %rsi, %rcx

    # Broadcast a into both lanes of xmm0: {a, a}
    shufpd  $0, %xmm0, %xmm0

    # Number of full 8-double blocks.
    movq    %rdi, %rax
    shrq    $3, %rax
    testq   %rax, %rax
    je      .Lremainder

.Lloop:
    # 8 doubles per iteration (4 x 2-lane mulpd)
    movupd  0(%rcx), %xmm1
    mulpd   %xmm0, %xmm1
    movupd  %xmm1, 0(%rcx)

    movupd  16(%rcx), %xmm2
    mulpd   %xmm0, %xmm2
    movupd  %xmm2, 16(%rcx)

    movupd  32(%rcx), %xmm3
    mulpd   %xmm0, %xmm3
    movupd  %xmm3, 32(%rcx)

    movupd  48(%rcx), %xmm4
    mulpd   %xmm0, %xmm4
    movupd  %xmm4, 48(%rcx)

    addq    $64, %rcx
    decq    %rax
    jne     .Lloop

.Lremainder:
    # Remaining elements: n mod 8
    movq    %rdi, %rax
    andq    $7, %rax

    cmpq    $4, %rax
    jb      .Lrem_lt4
    movupd  0(%rcx), %xmm1
    mulpd   %xmm0, %xmm1
    movupd  %xmm1, 0(%rcx)
    movupd  16(%rcx), %xmm2
    mulpd   %xmm0, %xmm2
    movupd  %xmm2, 16(%rcx)
    addq    $32, %rcx
    subq    $4, %rax

.Lrem_lt4:
    testq   $2, %rax
    je      .Lrem1
    movupd  (%rcx), %xmm1
    mulpd   %xmm0, %xmm1
    movupd  %xmm1, (%rcx)
    addq    $16, %rcx

.Lrem1:
    testq   $1, %rax
    je      .Ldone
    movsd   (%rcx), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rcx)

.Ldone:
    ret
    .size scal, .-scal
