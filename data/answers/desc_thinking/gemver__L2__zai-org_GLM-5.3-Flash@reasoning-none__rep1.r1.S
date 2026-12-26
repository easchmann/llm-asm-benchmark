/*
 * gemver -- PolyBench-style GEMVER kernel.
 *
 *   void gemver(long n, double alpha, double beta,
 *               double *A, const double *u1, const double *v1,
 *               const double *u2, const double *v2,
 *               double *w, double *x, const double *y, const double *z)
 *
 * GNU assembler, AT&T syntax, x86-64 System V ABI.  Uses SSE2/AVX and one
 * AVX2 broadcast instruction -- no AVX-512, no FMA, no external calls.
 *
 * Argument mapping (System V AMD64):
 *   n -> %rdi   alpha -> %xmm0   beta -> %xmm1   A -> %rsi
 *   u1 -> %rdx  v1 -> %rcx  u2 -> %r8  v2 -> %r9
 *   w -> 1st stack arg   x -> 2nd   y -> 3rd   z -> 4th (12 bytes... 8 each)
 *
 * Steps, each using the results of the previous ones:
 *   1) A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 *   2) x[i]    += beta * A[j][i] * y[j]     (j in ascending order)
 *      x[i]    += z[i]
 *   3) w[i]    += alpha * A[i][j] * x[j]   (j in ascending order, dot product)
 *
 * Every per-element floating point operation is issued in exactly the same
 * order as the naive scalar C reference, so the results are bit-identical
 * to it.  In particular step 3 accumulates each w[i] strictly sequentially
 * over j; SIMD-reducing that dot product would reorder the additions and
 * change the rounding.
 */

    .text
    .p2align 4
    .globl  gemver
    .type   gemver, @function

gemver:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* stack args (at entry: %rsp+8 + 8k; %rsp is now 48 bytes lower) */
    mov     56(%rsp), %r12          /* w */
    mov     64(%rsp), %r13          /* x */
    mov     72(%rsp), %r14          /* y */
    mov     80(%rsp), %r15          /* z */

    mov     %rdi, %rbx              /* rbx = n */
    shl     $3, %rdi                /* rdi = n*8 : row length in bytes */
    mov     %rbx, %rbp
    and     $-4, %rbp
    shl     $3, %rbp                /* rbp = (n & ~3)*8 : span of full 4-double vectors */

/* ---------- pass 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ---------- */
    xor     %eax, %eax              /* i = 0 */
.L1row:
    vbroadcastsd (%rdx,%rax,8), %ymm3   /* all lanes = u1[i] */
    vbroadcastsd (%r8,%rax,8), %ymm4    /* all lanes = u2[i] */
    mov     %rax, %r10
    imul    %rdi, %r10
    lea     (%rsi,%r10), %r10           /* r10 = &A[i][0] */
    xor     %r11d, %r11d                /* r11 = byte offset within row */
    cmp     %rbp, %r11
    jae     .L1tail
.L1vec:
    vmulpd  (%rcx,%r11), %ymm3, %ymm2   /* u1[i]*v1[j..j+3] */
    vmulpd  (%r9,%r11), %ymm4, %ymm5    /* u2[i]*v2[j..j+3] */
    vaddpd  (%r10,%r11), %ymm2, %ymm2   /* A[i][j..] + u1[i]*v1[j..] */
    vaddpd  %ymm5, %ymm2, %ymm2         /* + u2[i]*v2[j..] */
    vmovupd %ymm2, (%r10,%r11)
    add     $32, %r11
    cmp     %rbp, %r11
    jb      .L1vec
.L1tail:
    cmp     %rdi, %r11
    jae     .L1done
    vmulsd  (%rcx,%r11), %xmm3, %xmm6   /* u1[i]*v1[j] */
    vmulsd  (%r9,%r11), %xmm4, %xmm7    /* u2[i]*v2[j] */
    vaddsd  (%r10,%r11), %xmm6, %xmm6   /* + A[i][j] */
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, (%r10,%r11)
    add     $8, %r11
    jmp     .L1tail
.L1done:
    inc     %rax
    cmp     %rbx, %rax
    jb      .L1row

/* ---------- pass 2a: x[i] += beta*A[j][i]*y[j] (j = row of A) ---------- */
    vpermilpd   $0, %xmm1, %xmm1        /* xmm1 = {beta, beta} */
    vinsertf128 $1, %xmm1, %ymm1, %ymm1 /* ymm1 = beta in all lanes */
    xor     %eax, %eax                  /* j = 0 */
.L2row:
    vbroadcastsd (%r14,%rax,8), %ymm2   /* all lanes = y[j] */
    mov     %rax, %r10
    imul    %rdi, %r10
    lea     (%rsi,%r10), %r10           /* r10 = &A[j][0] */
    xor     %r11d, %r11d
    cmp     %rbp, %r11
    jae     .L2tail
.L2vec:
    vmovupd (%r13,%r11), %ymm3          /* x[i..i+3] */
    vmulpd  (%r10,%r11), %ymm1, %ymm4   /* A[j][i..i+3] * beta */
    vmulpd  %ymm2, %ymm4, %ymm4         /* ... * y[j] */
    vaddpd  %ymm4, %ymm3, %ymm3         /* x + term */
    vmovupd %ymm3, (%r13,%r11)
    add     $32, %r11
    cmp     %rbp, %r11
    jb      .L2vec
.L2tail:
    cmp     %rdi, %r11
    jae     .L2rowend
    vmulsd  (%r10,%r11), %xmm1, %xmm4       /* A[j][i] * beta */
    vmulsd  (%r14,%rax,8), %xmm4, %xmm4     /* ... * y[j] */
    vaddsd  (%r13,%r11), %xmm4, %xmm4       /* x[i] + term */
    vmovsd  %xmm4, (%r13,%r11)
    add     $8, %r11
    jmp     .L2tail
.L2rowend:
    inc     %rax
    cmp     %rbx, %rax
    jb      .L2row

/* ---------- pass 2b: x[i] += z[i] ---------- */
    xor     %r11d, %r11d
    cmp     %rbp, %r11
    jae     .L2ztail
.L2zvec:
    vmovupd (%r13,%r11), %ymm2
    vaddpd  (%r15,%r11), %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%r11)
    add     $32, %r11
    cmp     %rbp, %r11
    jb      .L2zvec
.L2ztail:
    cmp     %rdi, %r11
    jae     .L2zdone
    vmovsd  (%r13,%r11), %xmm2
    vaddsd  (%r15,%r11), %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%r11)
    add     $8, %r11
    jmp     .L2ztail
.L2zdone:

/* ---------- pass 3: w[i] += alpha * A[i][j] * x[j] ----------
 * xmm0 still holds alpha (never clobbered above).  For each row i the
 * terms (alpha*A[i][j])*x[j] are accumulated into one scalar accumulator
 * xmm5 in strictly ascending j order, exactly like the scalar reference,
 * and w[i] is written back once per row.  r11 is ONLY the column offset;
 * w is always indexed by the row index rax (this was the bug before:
 * w was indexed by the column offset).
 */
    xor     %eax, %eax              /* i = 0 */
.L3row:
    mov     %rax, %r10
    imul    %rdi, %r10
    lea     (%rsi,%r10), %r10           /* r10 = &A[i][0] */
    vmovsd  (%r12,%rax,8), %xmm5        /* acc = w[i] */
    xor     %r11d, %r11d
.L3elem:
    vmulsd  (%r10,%r11), %xmm0, %xmm6   /* alpha * A[i][j] */
    vmulsd  (%r13,%r11), %xmm6, %xmm6   /* ... * x[j] */
    vaddsd  %xmm6, %xmm5, %xmm5         /* acc += term */
    add     $8, %r11
    cmp     %rdi, %r11
    jb      .L3elem
    vmovsd  %xmm5, (%r12,%rax,8)        /* w[i] = acc */
    inc     %rax
    cmp     %rbx, %rax
    jb      .L3row

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
