.text
.align 16
.globl trmv
.type trmv, @function
trmv:
    /* System V AMD64 ABI arguments:
     *   rdi = n (long)
     *   rsi = L (const double *)
     *   rdx = x (const double *)
     *   rcx = y (double *)
     */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx          /* n */
    movq    %rsi, %r12          /* L (base) */
    movq    %rdx, %r13          /* x */
    movq    %rcx, %r14          /* y */

    testq   %rbx, %rbx
    jle     .Ldone

    /* Pre-compute n*8 (byte stride between rows) */
    movq    %rbx, %rbp
    salq    $3, %rbp            /* %rbp = n * 8 (row stride in bytes) */

    xorl    %r15d, %r15d        /* i = 0 */
    xorq    %r8, %r8            /* row_ptr = L + i * n * 8 = L initially */

.Louter_loop:
    /* Initialize 4 accumulators to zero */
    vxorpd  %ymm0, %ymm0, %ymm0

    xorl    %eax, %eax          /* j = 0 */

    /* Vector loop: process 4 doubles (ymm) per iteration while j+3 <= i */
    /* Check if j > i (no elements to process) */
    cmpq    %r15, %rax
    ja      .Lvec_done

    /* Check if j <= i-3 (i.e., at least 4 elements remain: j, j+1, j+2, j+3 <= i) */
    movq    %r15, %r9
    subq    $3, %r9             /* r9 = i - 3 */
    cmpq    %rax, %r9
    jl      .Lvec_done          /* if j > i-3, skip vector loop */

.Lvec_loop:
    /* Load L[i, j..j+3] from row_ptr + j*8 */
    vmovupd (%r8,%rax,8), %ymm4

    /* Load x[j..j+3] */
    vmovupd (%r13,%rax,8), %ymm5

    /* Multiply: ymm4 = L * x */
    vmulpd  %ymm5, %ymm4, %ymm4

    /* Accumulate into ymm0 (4 partial sums) */
    vaddpd  %ymm4, %ymm0, %ymm0

    addq    $4, %rax            /* j += 4 */
    cmpq    %rax, %r9
    jge     .Lvec_loop

.Lvec_done:
    /* Horizontal reduction of ymm0 (4 partial sums) -> scalar in xmm0 */
    vextractf128 $1, %ymm0, %xmm1   /* high 128 bits (sum2, sum3) */
    vaddpd  %xmm1, %xmm0, %xmm0     /* xmm0 = [sum0+sum2, sum1+sum3] */
    vhaddpd %xmm0, %xmm0, %xmm0     /* xmm0 = [sum0+sum1+sum2+sum3, ...] */

    /* Scalar remainder loop for j where j <= i */
    cmpq    %r15, %rax           /* j > i ? */
    jg      .Lstore_result

.Lrem_loop:
    /* Load L[i, j] and x[j] */
    vmovsd  (%r8,%rax,8), %xmm1
    vmulsd  (%r13,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %rax, %r15
    jge     .Lrem_loop

.Lstore_result:
    /* Store y[i] = sum */
    vmovsd  %xmm0, (%r14,%r15,8)

    /* Next row */
    incq    %r15                /* i++ */
    addq    %rbp, %r8           /* row_ptr += n*8 */
    cmpq    %r15, %rbx
    jg      .Louter_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size trmv, .-trmv
