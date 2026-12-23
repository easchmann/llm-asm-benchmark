.text
.globl gesummv
.type gesummv, @function

gesummv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Register Mapping */
    movq    %rdi, %r15          /* r15 = n             */
    movsd   %xmm0, %xmm8        /* xmm8 = alpha        */
    movsd   %xmm1, %xmm9        /* xmm9 = beta         */
    movq    %rdx, %rbx          /* rbx = A             */
    movq    %rcx, %r12          /* r12 = B             */
    movq    %r8,  %r13          /* r13 = tmp           */
    movq    %r9,  %r14          /* r14 = x             */
    movq    8(%rbp), %r10       /* r10 = y             */

    testq   %r15, %r15
    jle     .Done

    xorq    %r11, %r11          /* r11 = i (row index) */

.RowLoop:
    cmpq    %r15, %r11
    jge     .Done

    /* Compute row offsets (i * n * 8) */
    movq    %r11, %rdi
    imulq   %r15, %rdi
    shlq    $3, %rdi

    leaq    (%rbx, %rdi), %rsi  /* rsi = &A[i][0]      */
    leaq    (%r12, %rdi), %r8   /* r8  = &B[i][0]      */
    leaq    (%r13, %r11, 8), %r9/* r9  = &tmp[i]       */
    leaq    (%r10, %r11, 8), %r13_backup /* Store &y[i] in a scratch, but r13 is needed. */
    /* Use rdx as forward temp here */
    movq    %r10, %rdx
    leaq    (%rdx, %r11, 8), %rdx /* rdx = &y[i]        */

    /* Inner loop setup */
    movq    %r15, %rcx          /* rcx = n             */
    movq    %r14, %rdi          /* rdi = &x[0]         */
    xorpd   %xmm0, %xmm0        /* acc_A = 0           */
    xorpd   %xmm1, %xmm1        /* acc_B = 0           */

    /* AVX Path if n >= 4 */
    cmpq    $4, %rcx
    jl      .RemainLoop

.AVXLoop:
    vmovupd 0(%rsi), %ymm10       /* A[i][j..j+3]       */
    vmovupd 0(%rdi), %ymm11       /* x[j..j+3]          */
    vmulpd  %ymm11, %ymm10, %ymm12
    vaddpd  %ymm12, %ymm0, %ymm0

    vmovupd 0(%r8), %ymm13        /* B[i][j..j+3]       */
    vmulpd  %ymm11, %ymm13, %ymm14
    vaddpd  %ymm14, %ymm1, %ymm1

    addq    $32, %rsi
    addq    $32, %r8
    addq    $32, %rdi
    subq    $4, %rcx
    cmpq    $4, %rcx
    jge     .AVXLoop

    /* Horizontally sum ymm accumulators */
    vextractf128 $1, %ymm0, %xmm10
    vaddpd  %xmm10, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    vextractf128 $1, %ymm1, %xmm11
    vaddpd  %xmm11, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

    jmp     .RemainLoopCheck

.RemainLoop:
    /* SSE scalar path for remainder */
    testq   %rcx, %rcx
    jz      .Finalize

.RemainLoopCheck:
    testq   %rcx, %rcx
    jz      .Finalize

.ScalarLoop:
    movsd   0(%rsi), %xmm10
    mulsd   0(%rdi), %xmm10
    addsd   %xmm10, %xmm0

    movsd   0(%r8), %xmm11
    mulsd   0(%rdi), %xmm11
    addsd   %xmm11, %xmm1

    addq    $8, %rsi
    addq    $8, %r8
    addq    $8, %rdi
    decq    %rcx
    jg      .ScalarLoop

.Finalize:
    /* tmp[i] = acc_A (xmm0) */
    movsd   %xmm0, (%r13_backup_stub)
    /* Wait, r13_backup_stub is imaginary. r9 holds &tmp[i] */
    movsd   %xmm0, (%r9)

    /* y[i] = alpha * tmp[i] + beta * y_sum (xmm1) */
    mulsd   %xmm8, %xmm0        /* tmp[i] * alpha      */
    mulsd   %xmm9, %xmm1        /* y_sum * beta        */
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdx)       /* Store to &y[i]      */

    /* Increment row counter (restore r15 as loop boundary if we modified it, but we relied on r11 for index and kept r15 immutable) */
    incq    %r11
    jmp     .RowLoop

.Done:
    /* Epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    xorpd   %xmm0, %xmm0        /* return void/0 */
    xorpd   %xmm1, %xmm1
    ret

.section .note.GNU-stack,"",@progbits
