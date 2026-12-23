.text
.globl gesummv
.type gesummv, @function

/* System V AMD64 ABI:
   rdi = n, xmm0 = alpha, xmm1 = beta,
   rdx = A, rcx = B, r8 = tmp, r9 = x,
   stack+8 = y
*/

gesummv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments to callee-saved/fixed registers */
    movq    %rdi, %r15          /* r15 = n              */
    movsd   %xmm0, %xmm8        /* xmm8 = alpha         */
    movsd   %xmm1, %xmm9        /* xmm9 = beta          */
    movq    %rdx, %rbx          /* rbx = A              */
    movq    %rcx, %r12          /* r12 = B              */
    movq    %r8,  %r13          /* r13 = tmp            */
    movq    %r9,  %r14          /* r14 = x              */
    movq    8(%rbp), %r10       /* r10 = y              */

    testq   %r15, %r15
    jle     .Done

    xorq    %r11, %r11          /* r11 = i              */

.RowLoop:
    /* Compute row byte offset: i * n * 8 */
    movq    %r11, %rdi
    imulq   %r15, %rdi
    leaq    (%rbx, %rdi, 8), %rsi   /* rsi = &A[i][0]   */
    leaq    (%r12, %rdi, 8), %r8    /* r8  = &B[i][0]   */
    leaq    (%r13, %r11, 8), %r9    /* r9  = &tmp[i]    */
    leaq    (%r10, %r11, 8), %rdx   /* rdx = &y[i]      */

    /* Inner loop setup */
    movq    %r15, %rcx          /* rcx = n              */
    movq    %r14, %rdi          /* rdi = &x[0]          */
    vxorpd  %ymm0, %ymm0, %ymm0    /* acc_A = 0        */
    vxorpd  %ymm1, %ymm1, %ymm1    /* acc_B = 0        */

    /* AVX path if n >= 4 */
    cmpq    $4, %rcx
    jl      .PreScalar

.AVXLoop:
    vmovupd (%rsi), %ymm10
    vmovupd (%rdi), %ymm11
    vmulpd  %ymm10, %ymm11, %ymm12
    vaddpd  %ymm12, %ymm0, %ymm0

    vmovupd (%r8), %ymm13
    vmulpd  %ymm13, %ymm11, %ymm14
    vaddpd  %ymm14, %ymm1, %ymm1

    addq    $32, %rsi
    addq    $32, %r8
    addq    $32, %rdi
    subq    $4, %rcx
    cmpq    $4, %rcx
    jge     .AVXLoop

    /* Horizontally sum 4-wide accumulators down to scalars */
    vextractf128 $1, %ymm0, %xmm10
    vaddpd  %xmm10, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    vextractf128 $1, %ymm1, %xmm11
    vaddpd  %xmm11, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

    /* Jumping to scalar with scalar accumulators in xmm0/xmm1.
       PreScalar uses vxorpd on ymm0/ymm1 which would clobber those
       totals, so enter ScalarLoop directly here. */
    jmp     .ScalarLoop

.PreScalar:
    /* Only reached when n < 4, so vxorpd ymm0/ymm1 is safe. */
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1

.ScalarLoop:
    testq   %rcx, %rcx
    jz      .Finalize

    movsd   (%rsi), %xmm10
    mulsd   (%rdi), %xmm10
    addsd   %xmm10, %xmm0

    movsd   (%r8), %xmm11
    mulsd   (%rdi), %xmm11
    addsd   %xmm11, %xmm1

    addq    $8, %rsi
    addq    $8, %r8
    addq    $8, %rdi
    decq    %rcx
    jmp     .ScalarLoop

.Finalize:
    /* tmp[i] = acc_A */
    movsd   %xmm0, (%r9)

    /* y[i] = alpha * tmp[i] + beta * acc_B */
    mulsd   %xmm8, %xmm0
    mulsd   %xmm9, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdx)

    incq    %r11
    cmpq    %r15, %r11
    jl      .RowLoop

.Done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .note.GNU-stack,"",@progbits
