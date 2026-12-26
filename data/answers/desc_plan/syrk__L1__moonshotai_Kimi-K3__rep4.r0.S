/* syrk: symmetric rank-k update of the lower triangle of C.
 *
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A)
 *
 * C is n x n row-major, A is n x m row-major.
 * For 0 <= j <= i < n:
 *     C[i][j] = beta * C[i][j] + alpha * sum_{k=0}^{m-1} A[i][k] * A[j][k]
 *
 * System V arguments:
 *   RDI = n, RSI = m, XMM0 = alpha, XMM1 = beta, RDX = C, RCX = A
 *
 * Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).
 * All memory accesses are unaligned-tolerant (vmovupd/vmovsd).
 */

    .text
    .globl  syrk
    .type   syrk, @function
syrk:
    /* Save the callee-saved registers we use. */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* RAX = SIMD byte limit for the k loop: 32 * floor(m/4) */
    movq    %rsi, %rax
    shrq    $2, %rax
    shlq    $5, %rax

    /* R15 = row stride of A in bytes: 8 * m */
    leaq    (,%rsi,8), %r15

    xorq    %r8, %r8                /* i = 0 */

/* ---------------- outer loop over rows i ---------------- */
.Louter:
    cmpq    %rdi, %r8
    jge     .Ldone

    /* R11 = &A[i][0] = A + i * 8 * m */
    movq    %r8, %r10
    imulq   %rsi, %r10
    leaq    (%rcx,%r10,8), %r11

    /* R14 = &C[i][0] = C + i * 8 * n */
    movq    %r8, %r10
    imulq   %rdi, %r10
    leaq    (%rdx,%r10,8), %r14

    xorq    %r9, %r9                /* j = 0 */
    movq    %rcx, %rbx              /* RBX = &A[j][0] */

/* -------------- four-column blocks: j, j+1, j+2, j+3 -------------- */
.Lblock4:
    leaq    3(%r9), %r10
    cmpq    %r8, %r10               /* valid only while j+3 <= i */
    jg      .Ltail

    /* Row pointers for the four A rows (all exist because j+3 <= i < n). */
    leaq    (%rbx,%r15), %rbp       /* &A[j+1][0] */
    leaq    (%rbp,%r15), %r12       /* &A[j+2][0] */
    leaq    (%r12,%r15), %r13       /* &A[j+3][0] */

    /* Raw dot-product accumulators for the four columns. */
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7
    xorq    %r10, %r10              /* byte offset 8*k = 0 */

/* Vector k loop: four k values per iteration. */
.Lv4:
    cmpq    %rax, %r10
    jge     .Lv4_done
    vmovupd (%r11,%r10), %ymm8      /* A[i][k..k+3] */
    vmovupd (%rbx,%r10), %ymm9      /* A[j][k..k+3] */
    vmulpd  %ymm9, %ymm8, %ymm9
    vaddpd  %ymm9, %ymm4, %ymm4
    vmovupd (%rbp,%r10), %ymm9      /* A[j+1][k..k+3] */
    vmulpd  %ymm9, %ymm8, %ymm9
    vaddpd  %ymm9, %ymm5, %ymm5
    vmovupd (%r12,%r10), %ymm9      /* A[j+2][k..k+3] */
    vmulpd  %ymm9, %ymm8, %ymm9
    vaddpd  %ymm9, %ymm6, %ymm6
    vmovupd (%r13,%r10), %ymm9      /* A[j+3][k..k+3] */
    vmulpd  %ymm9, %ymm8, %ymm9
    vaddpd  %ymm9, %ymm7, %ymm7
    addq    $32, %r10
    jmp     .Lv4
.Lv4_done:

    /* Horizontally reduce each YMM accumulator to a scalar in its low lane. */
    vextractf128 $1, %ymm4, %xmm10
    vaddpd  %xmm10, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm10
    vaddsd  %xmm10, %xmm4, %xmm4

    vextractf128 $1, %ymm5, %xmm10
    vaddpd  %xmm10, %xmm5, %xmm5
    vunpckhpd %xmm5, %xmm5, %xmm10
    vaddsd  %xmm10, %xmm5, %xmm5

    vextractf128 $1, %ymm6, %xmm10
    vaddpd  %xmm10, %xmm6, %xmm6
    vunpckhpd %xmm6, %xmm6, %xmm10
    vaddsd  %xmm10, %xmm6, %xmm6

    vextractf128 $1, %ymm7, %xmm10
    vaddpd  %xmm10, %xmm7, %xmm7
    vunpckhpd %xmm7, %xmm7, %xmm10
    vaddsd  %xmm10, %xmm7, %xmm7

/* Scalar k loop for the remaining m mod 4 elements (R15 = 8*m). */
.Ls4:
    cmpq    %r15, %r10
    jge     .Ls4_done
    vmovsd  (%r11,%r10), %xmm8      /* A[i][k] */
    vmovsd  (%rbx,%r10), %xmm9
    vmulsd  %xmm8, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm4, %xmm4
    vmovsd  (%rbp,%r10), %xmm9
    vmulsd  %xmm8, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm5, %xmm5
    vmovsd  (%r12,%r10), %xmm9
    vmulsd  %xmm8, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm6, %xmm6
    vmovsd  (%r13,%r10), %xmm9
    vmulsd  %xmm8, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm7, %xmm7
    addq    $8, %r10
    jmp     .Ls4
.Ls4_done:

    /* Store C[i][j+q] = beta*C[i][j+q] + alpha*sum_q, q = 0..3. */
    leaq    (%r14,%r9,8), %r10      /* &C[i][j] */

    vmulsd  %xmm0, %xmm4, %xmm11    /* alpha * sum */
    vmovsd  0(%r10), %xmm12
    vmulsd  %xmm1, %xmm12, %xmm12   /* beta * C */
    vaddsd  %xmm12, %xmm11, %xmm11
    vmovsd  %xmm11, 0(%r10)

    vmulsd  %xmm0, %xmm5, %xmm11
    vmovsd  8(%r10), %xmm12
    vmulsd  %xmm1, %xmm12, %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11
    vmovsd  %xmm11, 8(%r10)

    vmulsd  %xmm0, %xmm6, %xmm11
    vmovsd  16(%r10), %xmm12
    vmulsd  %xmm1, %xmm12, %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11
    vmovsd  %xmm11, 16(%r10)

    vmulsd  %xmm0, %xmm7, %xmm11
    vmovsd  24(%r10), %xmm12
    vmulsd  %xmm1, %xmm12, %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11
    vmovsd  %xmm11, 24(%r10)

    addq    $4, %r9                 /* j += 4 */
    leaq    (%rbx,%r15,4), %rbx     /* RBX += 4 * SA */
    jmp     .Lblock4

/* -------- one-column tail loop: remaining (i+1) mod 4 columns -------- */
.Ltail:
    cmpq    %r8, %r9                /* while j <= i */
    jg      .Lrow_done

    vxorpd  %ymm4, %ymm4, %ymm4     /* raw dot-product accumulator */
    xorq    %r10, %r10              /* byte offset 8*k = 0 */

.Lv1:
    cmpq    %rax, %r10
    jge     .Lv1_done
    vmovupd (%r11,%r10), %ymm8      /* A[i][k..k+3] */
    vmovupd (%rbx,%r10), %ymm9      /* A[j][k..k+3] */
    vmulpd  %ymm9, %ymm8, %ymm9
    vaddpd  %ymm9, %ymm4, %ymm4
    addq    $32, %r10
    jmp     .Lv1
.Lv1_done:

    /* Horizontal reduction of YMM4 to a scalar in the low lane of XMM4. */
    vextractf128 $1, %ymm4, %xmm10
    vaddpd  %xmm10, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm10
    vaddsd  %xmm10, %xmm4, %xmm4

.Ls1:
    cmpq    %r15, %r10
    jge     .Ls1_done
    vmovsd  (%r11,%r10), %xmm8      /* A[i][k] */
    vmovsd  (%rbx,%r10), %xmm9      /* A[j][k] */
    vmulsd  %xmm8, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm4, %xmm4
    addq    $8, %r10
    jmp     .Ls1
.Ls1_done:

    /* C[i][j] = beta * C[i][j] + alpha * sum */
    vmulsd  %xmm0, %xmm4, %xmm11
    vmovsd  (%r14,%r9,8), %xmm12
    vmulsd  %xmm1, %xmm12, %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11
    vmovsd  %xmm11, (%r14,%r9,8)

    incq    %r9                     /* ++j */
    addq    %r15, %rbx              /* next row of A */
    jmp     .Ltail

.Lrow_done:
    incq    %r8                     /* ++i */
    jmp     .Louter

/* ------------------------------ epilogue ------------------------------ */
.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
