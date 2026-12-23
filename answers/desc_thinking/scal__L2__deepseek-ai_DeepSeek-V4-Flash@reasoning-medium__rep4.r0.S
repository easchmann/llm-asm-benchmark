/* scal: void scal(long n, double a, double *x) */
    .text
    .globl scal
    .type scal, @function
scal:
    # rdi = n, xmm0 = a, rdx = x
    movq    %rdx, %rsi          # rsi = x
    movq    %rdi, %r8           # r8 = n

    # duplicate a into both lanes of xmm0 (for packed multiplication)
    unpcklpd %xmm0, %xmm0       # xmm0 = [a, a]

    # number of 2-element pairs
    movq    %r8, %rcx
    shrq    $1, %rcx            # rcx = n / 2
    je      .Lscalar_remainder  # if zero, go to scalar tail

.Lvector_loop:
    movupd  (%rsi), %xmm1       # load 2 doubles
    mulpd   %xmm0, %xmm1        # multiply by a
    movupd  %xmm1, (%rsi)       # store back
    addq    $16, %rsi           # advance pointer by 2 doubles
    decq    %rcx
    jnz     .Lvector_loop

.Lscalar_remainder:
    testq   $1, %r8             # check if n is odd
    jz      .Ldone
    movsd   (%rsi), %xmm1       # load last element
    mulsd   %xmm0, %xmm1        # multiply by a (low lane)
    movsd   %xmm1, (%rsi)       # store back

.Ldone:
    ret
    .size scal, .-scal
