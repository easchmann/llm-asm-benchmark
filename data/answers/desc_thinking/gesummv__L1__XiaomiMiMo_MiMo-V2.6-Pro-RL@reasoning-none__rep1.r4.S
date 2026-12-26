.text
.globl gesummv
.type gesummv, @function

/*
 * System V AMD64:
 *   rdi = n, xmm0 = alpha, xmm1 = beta,
 *   rdx = A, rcx = B, r8 = tmp, r9 = x,
 *   8(%rsp) = y (on entry).
 */
gesummv:
    /* We don't use a frame pointer. Save callee-saved regs we use
     * and keep 16-byte stack alignment after the pushed return addr. */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    /* pushed 5 regs + 8-byte ret addr = 48 bytes -> still 8 mod 16. */
    subq    $8, %rsp

    movq    %rdi, %r15          /* r15 = n */
    movsd   %xmm0, %xmm8        /* xmm8 = alpha */
    movsd   %xmm1, %xmm9        /* xmm9 = beta */
    movq    %rdx, %rbx          /* rbx = A */
    movq    %rcx, %r12          /* r12 = B */
    movq    %r8,  %r13          /* r13 = tmp */
    movq    %r9,  %r14          /* r14 = x */
    movq    56(%rsp), %r11      /* r11 = y  ( 5*8 saved regs + 8 pad + 8 ret = 56 ) */

    testq   %r15, %r15
    jle     .Done

    xorq    %r10, %r10          /* r10 = i */

.RowLoop:
    /* rdi_scratch = i*n, base pointers for A row and B row */
    movq    %r10, %rax
    imulq   %r15, %rax
    leaq    (%rbx, %rax, 8), %rsi   /* rsi = &A[i][0] (A cursor) */
    leaq    (%r12, %rax, 8), %rcx   /* rcx = &B[i][0] (B cursor) */
    /* tmp[i] address later; y[i] address later */

    movq    %r14, %rdi              /* rdi = x cursor = &x[0] */

    /* 4-way AVX unrolled reduction using 2 separate ymm accumulators. */
    vxorpd  %ymm0, %ymm0, %ymm0     /* accA */
    vxorpd  %ymm1, %ymm1, %ymm1     /* accB */

    movq    %r15, %rdx              /* rdx = remaining count */
    cmpq    $4, %rdx
    jb      .ScalarOnly

.AVXLoop:
    vmovupd (%rdi), %ymm4           /* 4 doubles of x */
    vmovupd (%rsi), %ymm5           /* 4 doubles of A row */
    vmulpd  %ymm5, %ymm4, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0

    vmovupd (%rcx), %ymm7           /* 4 doubles of B row */
    vmulpd  %ymm7, %ymm4, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1

    addq    $32, %rsi
    addq    $32, %rcx
    addq    $32, %rdi
    subq    $4, %rdx
    cmpq    $4, %rdx
    jae     .AVXLoop

    /* Reduce ymm accumulators to scalar in xmm2/xmm3 without destroying
     * them in a way that pollutes remainder handling. */
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm2     /* xmm2 = sumA lower+upper halves */
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm3     /* xmm3 = sumB lower+upper halves */

    /* Further reduce xmm2/xmm3 using hadd in temp regs. */
    vmovapd %xmm2, %xmm4
    vshufpd $1, %xmm2, %xmm2, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm2     /* xmm2 = total A so far */
    vmovapd %xmm3, %xmm4
    vshufpd $1, %xmm3, %xmm3, %xmm3
    vaddsd  %xmm4, %xmm3, %xmm3     /* xmm3 = total B so far */

    vmovsd  %xmm2, %xmm0            /* keep totals in xmm0/xmm2 (scalar) */
    vmovsd  %xmm3, %xmm1            /* hmm, use fixed placement below */
    /* To keep simple, put totals in xmm6 (sumA) and xmm7 (sumB). */
    vmovsd  %xmm2, %xmm6
    vmovsd  %xmm3, %xmm7
    jmp     .ScalarRem

.ScalarOnly:
    vxorpd  %xmm6, %xmm6, %xmm6
    vxorpd  %xmm7, %xmm7, %xmm7

.ScalarRem:
    /* rdx = remaining element count */
    testq   %rdx, %rdx
    jz      .FinishRow

.ScalarLoop:
    movsd   (%rdi), %xmm10
    movsd   (%rsi), %xmm11
    mulsd   %xmm10, %xmm11
    addsd   %xmm11, %xmm6

    movsd   (%rcx), %xmm12
    mulsd   %xmm10, %xmm12
    addsd   %xmm12, %xmm7

    addq    $8, %rsi
    addq    $8, %rcx
    addq    $8, %rdi
    decq    %rdx
    jnz     .ScalarLoop

.FinishRow:
    /* Store tmp[i] = sumA(xmm6) */
    movq    %r10, %rax
    imulq   %r15, %rax
    /* &tmp[i] = r13 + r10*8 */
    leaq    (%r13, %r10, 8), %rsi
    movsd   %xmm6, (%rsi)

    /* y[i] = alpha * sumA + beta * sumB */
    mulsd   %xmm8, %xmm6
    mulsd   %xmm9, %xmm7
    addsd   %xmm7, %xmm6
    leaq    (%r11, %r10, 8), %rsi
    movsd   %xmm6, (%rsi)

    incq    %r10
    cmpq    %r15, %r10
    jb      .RowLoop

.Done:
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.section .note.GNU-stack,"",@progbits
