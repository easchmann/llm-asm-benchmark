/* axpy: y[i] = a * x[i] + y[i] for i = 0..n-1 */
    .globl axpy
axpy:
    /* Arguments:
     *   rdi = n (long)
     *   xmm0 = a (double)
     *   rsi = x (const double*)
     *   rdx = y (double*)
     */

    /* Number of pairs (2 doubles per iteration) and remainder */
    movq    %rdi, %rax          # rax = n
    shrq    $1, %rax            # rax = n/2
    movq    %rax, %rcx          # rcx = pairs
    andq    $1, %rdi            # rdi = n % 2 (remainder)

    /* Broadcast a to both lanes of xmm1 */
    movsd   %xmm0, %xmm1
    unpcklpd %xmm1, %xmm1       # xmm1 = [a, a]

    /* Process pairs */
    testq   %rcx, %rcx
    jz      .Lremainder
.Lpair_loop:
    movupd  (%rsi), %xmm2       # load 2 doubles from x
    movupd  (%rdx), %xmm3       # load 2 doubles from y
    mulpd   %xmm1, %xmm2        # xmm2 = a * x
    addpd   %xmm3, %xmm2        # xmm2 = a*x + y
    movupd  %xmm2, (%rdx)       # store result to y
    addq    $16, %rsi           # advance x by 2 doubles
    addq    $16, %rdx           # advance y by 2 doubles
    decq    %rcx
    jnz     .Lpair_loop

    /* Handle remaining element (if any) */
.Lremainder:
    testq   %rdi, %rdi
    jz      .Ldone
    movsd   (%rsi), %xmm2       # load x[i]
    movsd   (%rdx), %xmm3       # load y[i]
    mulsd   %xmm0, %xmm2        # xmm2 = a * x[i]
    addsd   %xmm3, %xmm2        # xmm2 = a*x[i] + y[i]
    movsd   %xmm2, (%rdx)       # store result to y

.Ldone:
    ret
