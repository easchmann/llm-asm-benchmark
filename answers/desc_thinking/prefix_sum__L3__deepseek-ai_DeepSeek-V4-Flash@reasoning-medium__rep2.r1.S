/* prefix_sum: compute prefix sums of an array of longs */
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    /* rdi = n, rsi = a, rdx = out */
    movq    %rdi, %rcx          /* rcx = n (remaining element count) */
    xorq    %r8, %r8            /* r8 = running carry = 0 */

.Lloop:
    cmpq    $2, %rcx
    jl      .Lscalar            /* fewer than 2 elements left */

    /* --- process one pair (two longs) --- */
    movdqu  (%rsi), %xmm0       /* xmm0 = [a[i+1], a[i]] (low = first) */
    movdqa  %xmm0, %xmm1
    pslldq  $8, %xmm1           /* xmm1 = [a[i], 0] (high = first) */
    paddq   %xmm1, %xmm0        /* xmm0 = [a[i]+a[i+1], a[i]] */

    /* add carry into both elements */
    movq    %r8, %xmm2
    punpcklqdq %xmm2, %xmm2     /* xmm2 = [carry, carry] */
    paddq   %xmm2, %xmm0        /* xmm0 = [carry+a[i]+a[i+1], carry+a[i]] */

    movdqu  %xmm0, (%rdx)       /* store two results (low first) */

    /* update carry = last result (high 64 bits of xmm0) */
    movhlps %xmm0, %xmm1        /* xmm1 low = high lane of xmm0 */
    movq    %xmm1, %r8

    addq    $16, %rsi           /* advance input  by 2 longs */
    addq    $16, %rdx           /* advance output by 2 longs */
    subq    $2, %rcx
    jmp     .Lloop

.Lscalar:
    cmpq    $0, %rcx
    je      .Ldone
    /* handle last single element */
    movq    (%rsi), %r10
    addq    %r8, %r10           /* prefix sum = carry + a[i] */
    movq    %r10, (%rdx)

.Ldone:
    ret

.size prefix_sum, .-prefix_sum
.section .note.GNU-stack,"",@progbits
