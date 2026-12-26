/*
 * gemver - x86-64 AVX implementation (GNU assembler, AT&T syntax, System V ABI).
 *
 * void gemver(long n, double alpha, double beta,
 *             double *A, const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z);
 *
 *   A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]          (A is updated)
 *   x[i]    += beta * sum_j A[j][i]*y[j]          (x is updated)
 *   x[i]    += z[i]
 *   w[i]    += alpha * sum_j A[i][j]*x[j]         (w is updated)
 *
 * Vector width: 4 doubles (256-bit AVX). Scalar tails handle n mod 4.
 * Step 2 is carried out row-by-row, but every x[i] still receives its
 * summands in ascending-j order, so results match the scalar loops.
 *
 * Register usage:
 *   rbx = n, r12 = A, r13 = x, r14 = w, r15 = y, rbp = z
 *   r11 = n*8 (bytes per row), r10 = bytes covered by complete 4-wide chunks
 *   xmm6 = alpha, xmm7 = beta
 *   rax, rcx, rdx, rsi, rdi, r8, r9, xmm/ymm 0-5 : temporaries
 * Stack: 0(%rsp) = spilled copy of beta (for a memory-form broadcast).
 */

    .text
    .p2align 4
    .globl gemver
    .type   gemver, @function

gemver:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

/* fasten arguments into callee-saved registers */
    movq    %rdi, %rbx              /* n  */
    movq    %rsi, %r12              /* A  */
    movq    %rdx, %rdi              /* u1 (walking pointer in step 1) */
    movq    64(%rsp), %r14          /* w  (stack argument) */
    movq    72(%rsp), %r13          /* x  (stack argument) */
    movq    80(%rsp), %r15          /* y  (stack argument) */
    movq    88(%rsp), %rbp          /* z  (stack argument) */
    vmovapd %xmm0, %xmm6            /* alpha */
    vmovapd %xmm1, %xmm7            /* beta (scalar) */
    vmovsd  %xmm1, (%rsp)           /* spill beta for broadcast below */
    /* rcx = v1, r8 = u2 (walking), r9 = v2 exactly as passed in */

    movq    %rbx, %r11
    shlq    $3, %r11                /* r11 = n*8 bytes (row stride / x,z length) */
    movq    %rbx, %r10
    shrq    $2, %r10
    shlq    $5, %r10                /* r10 = (n/4)*32 bytes (vector part) */

/* ---------------- step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ---------- */
    movq    %r12, %rdx              /* rdx = &A[i][0] */
    xorl    %eax, %eax              /* i = 0 */
.Lstep1_i:
    cmpq    %rbx, %rax
    jge     .Lstep2_s
    vbroadcastsd (%rdi), %ymm0      /* u1[i] in all lanes */
    vbroadcastsd (%r8), %ymm1       /* u2[i] in all lanes */
    xorl    %esi, %esi              /* j = 0 (byte offset within row) */
.Lstep1_v:
    cmpq    %r10, %rsi
    jge     .Lstep1_t
    vmovupd (%rdx,%rsi), %ymm2      /* A[i][j..j+3] */
    vmovupd (%rcx,%rsi), %ymm3      /* v1[j..j+3] */
    vmulpd  %ymm0, %ymm3, %ymm3     /* u1[i]*v1[...] */
    vaddpd  %ymm3, %ymm2, %ymm2     /* A + u1(i)*v1 */
    vmovupd (%r9,%rsi), %ymm3       /* v2[j..j+3] */
    vmulpd  %ymm1, %ymm3, %ymm3     /* u2[i]*v2[...] */
    vaddpd  %ymm3, %ymm2, %ymm2     /* + u2(i)*v2 */
    vmovupd %ymm2, (%rdx,%rsi)
    addq    $32, %rsi
    jmp     .Lstep1_v
.Lstep1_t:                          /* scalar tail (fewer than 4 columns) */
    cmpq    %r11, %rsi
    jge     .Lstep1_n
    vmovsd  (%rdx,%rsi), %xmm2
    vmovsd  (%rcx,%rsi), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  (%r9,%rsi), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%rsi)
    addq    $8, %rsi
    jmp     .Lstep1_t
.Lstep1_n:
    addq    $8, %rdi                /* advance u1, u2 and row base */
    addq    $8, %r8
    addq    %r11, %rdx
    incq    %rax
    jmp     .Lstep1_i

/* ---------------- step 2: x[i] += beta * sum_j A[j][i]*y[j] ------------- */
/* Implemented as x[i] += (beta*A[j][i])*y[j], one row of A at a time.      */
.Lstep2_s:
    movq    %r12, %rdx              /* rdx = &A[j][0] */
    xorl    %eax, %eax              /* j = 0 */
    vbroadcastsd (%rsp), %ymm1      /* beta in all lanes */
.Lstep2_i:
    cmpq    %rbx, %rax
    jge     .Lstep3_s
    vbroadcastsd (%r15,%rax,8), %ymm0  /* y[j] broadcast (low lane = y[j]) */
    xorl    %esi, %esi              /* i = 0 (byte offset) */
.Lstep2_v:
    cmpq    %r10, %rsi
    jge     .Lstep2_t
    vmovupd (%rdx,%rsi), %ymm2      /* A[j][i..i+3] */
    vmulpd  %ymm1, %ymm2, %ymm2     /* beta * A */
    vmulpd  %ymm0, %ymm2, %ymm2     /*    * y[j] */
    vaddpd  (%r13,%rsi), %ymm2, %ymm3
    vmovupd %ymm3, (%r13,%rsi)
    addq    $32, %rsi
    jmp     .Lstep2_v
.Lstep2_t:
    cmpq    %r11, %rsi
    jge     .Lstep2_n
    vmovsd  (%rdx,%rsi), %xmm2
    vmulsd  %xmm7, %xmm2, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  (%r13,%rsi), %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rsi)
    addq    $8, %rsi
    jmp     .Lstep2_t
.Lstep2_n:
    addq    %r11, %rdx
    incq    %rax
    jmp     .Lstep2_i

/* ---------------- step 3: x[i] += z[i] ---------------------------------- */
.Lstep3_s:
    movq    %rbp, %rdx              /* rdx = z */
    xorl    %esi, %esi
.Lstep3_v:
    cmpq    %r10, %rsi
    jge     .Lstep3_t
    vmovupd (%rdx,%rsi), %ymm0
    vaddpd  (%r13,%rsi), %ymm0, %ymm1
    vmovupd %ymm1, (%r13,%rsi)
    addq    $32, %rsi
    jmp     .Lstep3_v
.Lstep3_t:
    cmpq    %r11, %rsi
    jge     .Lstep4_s
    vmovsd  (%rdx,%rsi), %xmm0
    vaddsd  (%r13,%rsi), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rsi)
    addq    $8, %rsi
    jmp     .Lstep3_t

/* ---------------- step 4: w[i] += alpha * sum_j A[i][j]*x[j] ------------ */
.Lstep4_s:
    movq    %r12, %rdx              /* rdx = &A[i][0] */
    movq    %r14, %r9               /* r9 = &w[i] */
    xorl    %eax, %eax              /* i = 0 */
.Lstep4_i:
    cmpq    %rbx, %rax
    jge     .Ldone
    vpxor   %ymm2, %ymm2, %ymm2    /* accumulator = 0 */
    xorl    %esi, %esi              /* j = 0 (byte offset) */
.Lstep4_v:
    cmpq    %r10, %rsi
    jge     .Lstep4_r
    vmovupd (%rdx,%rsi), %ymm3      /* A[i][j..j+3] */
    vmulpd  (%r13,%rsi), %ymm3, %ymm3  /* * x[j..j+3] */
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $32, %rsi
    jmp     .Lstep4_v
.Lstep4_r:                          /* horizontal reduction of the 4 lanes */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2    /* xmm2 = [p0+p2, p1+p3] */
.Lstep4_t:                          /* scalar tail products */
    cmpq    %r11, %rsi
    jge     .Lstep4_f
    vmovsd  (%rdx,%rsi), %xmm4
    vmulsd  (%r13,%rsi), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    addq    $8, %rsi
    jmp     .Lstep4_t
.Lstep4_f:
    vpermilpd $1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2    /* full row sum */
    vmulsd  %xmm6, %xmm2, %xmm2    /* * alpha */
    vmovsd  (%r9), %xmm4
    vaddsd  %xmm2, %xmm4, %xmm4    /* w[i] + alpha*sum */
    vmovsd  %xmm4, (%r9)
    addq    $8, %r9
    addq    %r11, %rdx
    incq    %rax
    jmp     .Lstep4_i

.Ldone:
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
