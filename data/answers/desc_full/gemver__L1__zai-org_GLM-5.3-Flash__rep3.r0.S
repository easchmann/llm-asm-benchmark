/* gemver - PolyBench-style kernel, x86-64 System V, GNU as (AT&T syntax).
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * Uses AVX (256-bit) + FMA3 (available on all AVX2 parts).  No AVX-512.
 */
    .text
    .globl  gemver
    .type   gemver, @function
    .align  16
gemver:
    /* --- prologue: save callee-saved regs, build small stack frame --- */
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $56, %rsp               /* frame still 16-byte aligned */

    /* frame layout (rsp-relative):
     *   [rsp+ 0] alpha      [rsp+ 8] beta
     *   [rsp+16] w          [rsp+24] x
     *   [rsp+32] y          [rsp+40] z
     * incoming stack args (after 48 bytes of pushes + 56 of sub = +104):
     *   [rsp+104] w  [rsp+112] x  [rsp+120] y  [rsp+128] z
     */
    movsd   %xmm0, 0(%rsp)          /* alpha */
    movsd   %xmm1, 8(%rsp)          /* beta  */
    mov     104(%rsp), %rax
    mov     %rax, 16(%rsp)          /* w */
    mov     112(%rsp), %rax
    mov     %rax, 24(%rsp)          /* x */
    mov     120(%rsp), %rax
    mov     %rax, 32(%rsp)          /* y */
    mov     128(%rsp), %rax
    mov     %rax, 40(%rsp)          /* z */

    mov     %rdi, %rbx              /* rbx = n  (persists) */
    mov     %rsi, %rbp              /* rbp = A  (persists) */
    mov     %rdx, %r12              /* r12 = u1 */
    mov     %rcx, %r13              /* r13 = v1 */
    mov     %r8,  %r14              /* r14 = u2 */
    mov     %r9,  %r15              /* r15 = v2 */

/* =================================================================
 * Phase 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 * Vectorized along j with 4-wide AVX FMA; scalar tail for n % 4.
 * ================================================================= */
    xorq    %r10, %r10              /* i = 0 */
.Lp1_i:
    cmp     %rbx, %r10
    jge     .Lp1_done
    vbroadcastsd    (%r12,%r10,8), %ymm4    /* u1[i] */
    vbroadcastsd    (%r14,%r10,8), %ymm5    /* u2[i] */
    mov     %r10, %r11
    imul    %rbx, %r11
    lea     (%rbp,%r11,8), %r11             /* row i of A */
    mov     %rbx, %rax
    and     $-4, %rax                       /* floor(n,4) * 4 */
    xorq    %rcx, %rcx                      /* j = 0 */
.Lp1_v:
    cmp     %rax, %rcx
    jge     .Lp1_t
    vmovupd (%r11,%rcx,8), %ymm0            /* A[i][j..j+3] */
    vmovupd (%r13,%rcx,8), %ymm1            /* v1[j..j+3]   */
    vmovupd (%r15,%rcx,8), %ymm2            /* v2[j..j+3]   */
    vfmadd231pd %ymm4, %ymm1, %ymm0         /* A += u1[i]*v1 */
    vfmadd231pd %ymm5, %ymm2, %ymm0         /* A += u2[i]*v2 */
    vmovupd %ymm0, (%r11,%rcx,8)
    add     $4, %rcx
    jmp     .Lp1_v
.Lp1_t:
    cmp     %rbx, %rcx
    jge     .Lp1_next
    vmulsd  (%r13,%rcx,8), %xmm4, %xmm1     /* u1[i]*v1[j] */
    vmulsd  (%r15,%rcx,8), %xmm5, %xmm2     /* u2[i]*v2[j] */
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%r11,%rcx,8), %xmm1, %xmm1     /* += A[i][j] */
    vmovsd  %xmm1, (%r11,%rcx,8)
    inc     %rcx
    jmp     .Lp1_t
.Lp1_next:
    inc     %r10
    jmp     .Lp1_i
.Lp1_done:

/* =================================================================
 * Phase 2/3: x[i] += beta * sum_j A[j][i]*y[j] ; x[i] += z[i]
 *
 * Process 4 columns at a time: A[j][i..i+3] is contiguous in memory,
 * so each row contributes one aligned-ish unaligned load broadcast-
 * multiplied by y[j] into a 4-lane accumulator (one lane per column).
 * Scalar tail handles n % 4 trailing columns.
 * ================================================================= */
    mov     24(%rsp), %r12          /* r12 = x */
    mov     32(%rsp), %r13          /* r13 = y */
    mov     40(%rsp), %r14          /* r14 = z */
    vbroadcastsd    8(%rsp), %ymm6  /* beta */
    mov     %rbx, %r8
    and     $-4, %r8                /* vector-block limit */
    lea     (%rbx,%rbx), %rdx
    shlq    $3, %rdx                /* rdx = n*8 : row byte stride */
    xorq    %r10, %r10              /* block start i = 0 */
.Lp23_b:
    cmp     %r8, %r10
    jge     .Lp23_tail
    lea     (%rbp,%r10,8), %rsi     /* &A[0][i] */
    vxorpd  %ymm0, %ymm0, %ymm0     /* 4 column accumulators */
    xorq    %rcx, %rcx              /* j = 0 */
    xorq    %rdi, %rdi              /* rdi = j * n * 8 */
.Lp23_v:
    cmp     %rbx, %rcx
    jge     .Lp23_ve
    vmovupd (%rsi,%rdi), %ymm1              /* A[j][i..i+3] */
    vbroadcastsd    (%r13,%rcx,8), %ymm2    /* y[j] */
    vfmadd231pd %ymm1, %ymm2, %ymm0
    inc     %rcx
    add     %rdx, %rdi
    jmp     .Lp23_v
.Lp23_ve:
    vmulpd  %ymm6, %ymm0, %ymm0             /* *= beta */
    vaddpd  (%r12,%r10,8), %ymm0, %ymm1     /* += x[i..i+3] */
    vaddpd  (%r14,%r10,8), %ymm1, %ymm1     /* += z[i..i+3] */
    vmovupd %ymm1, (%r12,%r10,8)
    add     $4, %r10
    jmp     .Lp23_b
.Lp23_tail:
    cmp     %rbx, %r10
    jge     .Lp23_done
    /* scalar: single column i = r10 */
    lea     (%rbp,%r10,8), %rsi
    vxorpd  %xmm0, %xmm0, %xmm0             /* sum */
    xorq    %rcx, %rcx
    xorq    %rdi, %rdi
.Lp23_st:
    cmp     %rbx, %rcx
    jge     .Lp23_se
    vmovsd  (%rsi,%rdi), %xmm1              /* A[j][i] */
    vmulsd  (%r13,%rcx,8), %xmm1, %xmm1     /* * y[j] */
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rcx
    add     %rdx, %rdi
    jmp     .Lp23_st
.Lp23_se:
    vmulsd  %xmm6, %xmm0, %xmm0             /* * beta */
    vaddsd  (%r12,%r10,8), %xmm0, %xmm0     /* + x[i] */
    vaddsd  (%r14,%r10,8), %xmm0, %xmm0     /* + z[i] */
    vmovsd  %xmm0, (%r12,%r10,8)
    inc     %r10
    jmp     .Lp23_tail
.Lp23_done:

/* =================================================================
 * Phase 4: w[i] += alpha * sum_j A[i][j]*x[j]
 * Row-major dot product, vectorized 4-wide with scalar tail,
 * horizontal sum at the end.
 * ================================================================= */
    mov     16(%rsp), %r12          /* r12 = w */
    mov     24(%rsp), %r13          /* r13 = x */
    vbroadcastsd    0(%rsp), %ymm6  /* alpha */
    xorq    %r10, %r10              /* i = 0 */
.Lp4_i:
    cmp     %rbx, %r10
    jge     .Lp4_done
    mov     %r10, %r11
    imul    %rbx, %r11
    lea     (%rbp,%r11,8), %rsi     /* row i of A */
    vxorpd  %ymm0, %ymm0, %ymm0     /* vector accumulator */
    vxorpd  %xmm3, %xmm3, %xmm3     /* scalar tail accumulator */
    mov     %rbx, %rax
    and     $-4, %rax
    xorq    %rcx, %rcx              /* j = 0 */
.Lp4_v:
    cmp     %rax, %rcx
    jge     .Lp4_t
    vmovupd (%rsi,%rcx,8), %ymm1            /* A[i][j..j+3] */
    vmovupd (%r13,%rcx,8), %ymm2            /* x[j..j+3] */
    vfmadd231pd %ymm2, %ymm1, %ymm0
    add     $4, %rcx
    jmp     .Lp4_v
.Lp4_t:
    cmp     %rbx, %rcx
    jge     .Lp4_h
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  (%r13,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    inc     %rcx
    jmp     .Lp4_t
.Lp4_h:
    vaddsd  %xmm3, %xmm0, %xmm0             /* fold tail into lane 0 */
    /* horizontal sum of 4 lanes */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0             /* {a0+a2, a1+a3} */
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0             /* total */
    vmulsd  %xmm6, %xmm0, %xmm0             /* * alpha */
    vaddsd  (%r12,%r10,8), %xmm0, %xmm0     /* + w[i] */
    vmovsd  %xmm0, (%r12,%r10,8)
    inc     %r10
    jmp     .Lp4_i
.Lp4_done:

/* --- epilogue --- */
    vzeroupper
    add     $56, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
.Lend_gemver:
    .size   gemver, .Lend_gemver - gemver
