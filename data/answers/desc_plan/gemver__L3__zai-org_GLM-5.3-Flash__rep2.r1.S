/* gemver — x86-64 GNU as, AT&T syntax, System V ABI
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 * Phase 2: x[i]    += beta * sum_j A[j][i]*y[j] + z[i]     (uses updated A)
 * Phase 3: w[i]    += alpha * sum_j A[i][j]*x[j]           (uses updated A and x)
 *
 * AVX2/AVX only (no AVX-512, no FMA3). All vector loads/stores are
 * unaligned (vmovupd / vmovsd); no alignment is ever assumed. All index
 * arithmetic is 64-bit.
 */

    .text
    .globl  gemver
    .type   gemver, @function
gemver:
    /* Preserve alpha / beta in scratch xmm registers (no calls are made). */
    vmovapd %xmm0, %xmm10                   /* xmm10 = alpha */
    vmovapd %xmm1, %xmm11                   /* xmm11 = beta  */

    /* IMPORTANT: push the callee-saved registers FIRST, then load the
     * stack arguments.  Loading them into rbx/rbp/r12/r13 before the
     * pushes would push w/x/y/z instead of the caller's register values,
     * and the pops would clobber them.  After the six pushes rsp has
     * moved down 48 bytes, so the stack args sit at 56/64/72/80(%rsp). */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     56(%rsp), %rbx                  /* w */
    mov     64(%rsp), %rbp                  /* x */
    mov     72(%rsp), %r12                  /* y */
    mov     80(%rsp), %r13                  /* z */

    /* Phase-1 register map:
     *   rbx = u1 base, rbp = u2 base, r12 = v1 base, r9 = v2 base
     *   r14 = A base, r15 = current A row, r10 = rowbytes = 8n,
     *   r11 = A end,   rsi = i, rdx/rcx/r8/rax/rdi = inner-loop scratch
     */
    mov     %rsi, %r14                      /* A  */
    mov     %rdx, %rbx                      /* u1 */
    mov     %r8,  %rbp                      /* u2 */
    mov     %rcx, %r12                      /* v1 */
    /* v2 stays in %r9 */

    mov     %rdi, %r10
    shl     $3, %r10                        /* rowbytes = 8n */
    mov     %rdi, %r11
    imul    %r10, %r11                      /* 8 * n * n */
    add     %r14, %r11                      /* one-past-the-end of A */
    mov     %r14, %r15                      /* current A row */
    xor     %esi, %esi                      /* i = 0 */

/* ---------------- Phase 1: A += u1 (x) v1 + u2 (x) v2 ---------------- */
.Lp1_rows:
    mov     %r12, %rdx                      /* v1 pointer  */
    mov     %r9,  %rcx                      /* v2 pointer  */
    mov     %r15, %r8                       /* A pointer   */
    mov     %r10, %rax
    shr     $5, %rax                        /* B = n >> 2 (full blocks) */
    jz      .Lp1_tailprep
    vmovsd  (%rbx,%rsi,8), %xmm5
    vbroadcastsd %xmm5, %ymm0                /* u1[i] in all lanes */
    vmovsd  (%rbp,%rsi,8), %xmm5
    vbroadcastsd %xmm5, %ymm1                /* u2[i] in all lanes */
.Lp1_inner:
    vmovupd (%rdx), %ymm2                    /* v1[j..j+3] */
    vmulpd  %ymm0, %ymm2, %ymm2              /* u1[i]*v1[j..] */
    vmovupd (%rcx), %ymm3                    /* v2[j..j+3] */
    vmulpd  %ymm1, %ymm3, %ymm3              /* u2[i]*v2[j..] */
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd (%r8), %ymm4                     /* A[i][j..j+3] */
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%r8)
    add     $32, %rdx
    add     $32, %rcx
    add     $32, %r8
    dec     %rax
    jnz     .Lp1_inner
.Lp1_tailprep:
    mov     %r10, %rdi
    shr     $3, %rdi
    and     $3, %rdi                         /* T = n & 3 */
    jz      .Lp1_nextrow
.Lp1_tail:
    vmovsd  (%rbx,%rsi,8), %xmm2             /* u1[i] */
    vmovsd  (%rdx), %xmm3                    /* v1[j] */
    vmulsd  %xmm3, %xmm2, %xmm2
    vmovsd  (%rbp,%rsi,8), %xmm3             /* u2[i] */
    vmovsd  (%rcx), %xmm4                    /* v2[j] */
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  (%r8), %xmm4                     /* A[i][j] */
    vaddsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%r8)
    add     $8, %rdx
    add     $8, %rcx
    add     $8, %r8
    dec     %rdi
    jnz     .Lp1_tail
.Lp1_nextrow:
    add     $1, %rsi
    add     %r10, %r15
    cmp     %r11, %r15
    jne     .Lp1_rows

/* ---------------- Phase 2: x += beta * A^T y + z ---------------- */
    /* Reload the pointers phase 1 clobbered (stack args are at
     * 56/64/72/80(%rsp) for the whole function: six pushes, no calls). */
    mov     56(%rsp), %rbx                   /* w */
    mov     64(%rsp), %rbp                   /* x */
    mov     72(%rsp), %r12                   /* y */
    mov     80(%rsp), %r13                   /* z */

    mov     %r10, %rdi
    shr     $3, %rdi                         /* n (rowbytes still alive) */
    mov     %rdi, %r9
    shr     $2, %r9                          /* number of full 4-column blocks */
    jz      .Lp2_tailprep
    lea     (%r12,%rdi,8), %rax              /* y end pointer */
    xor     %r11d, %r11d                     /* column byte offset */
    vbroadcastsd %xmm11, %ymm7                /* beta broadcast */

    /* Register map for the block sweep:
     *   ymm0    lane-wise accumulator for columns i0..i0+3
     *   ymm7    broadcast beta
     *   r11     byte offset of the column block inside x / z / A rows
     *   rsi/rdx walking y / A pointers, rax = y end, r9 = block counter
     */
.Lp2_blocks:
    vxorpd  %ymm0, %ymm0, %ymm0
    mov     %r12, %rsi
    lea     (%r14,%r11,1), %rdx              /* A[0][i0] */
.Lp2_inner:
    vmovsd  (%rsi), %xmm5
    vbroadcastsd %xmm5, %ymm4                 /* y[j] in all lanes */
    vmovupd (%rdx), %ymm5                     /* A[j][i0..i0+3] */
    vmulpd  %ymm4, %ymm5, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0               /* lane k += A[j][i0+k]*y[j] */
    add     $8, %rsi
    add     %r10, %rdx                        /* next row (stride = rowbytes) */
    cmp     %rax, %rsi
    jb      .Lp2_inner
    vmulpd  %ymm7, %ymm0, %ymm0               /* beta * sums */
    vmovupd (%rbp,%r11,1), %ymm1              /* x block */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r13,%r11,1), %ymm1              /* z block */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rbp,%r11,1)              /* store new x block */
    add     $32, %r11
    dec     %r9
    jnz     .Lp2_blocks

.Lp2_tailprep:
    mov     %rdi, %r9
    and     $3, %r9                           /* T tail columns */
    jz      .Lp2_done
    mov     %r10, %r11
    and     $-32, %r11                        /* byte offset = 32 * (n>>2) */
.Lp2_tail_cols:
    vxorpd  %xmm0, %xmm0, %xmm0
    lea     (%r14,%r11,1), %rdx               /* A[0][i] */
    mov     %r12, %rsi
    mov     %rdi, %rax                        /* j counter = n */
.Lp2_tail_inner:
    vmovsd  (%rdx), %xmm1                     /* A[j][i] */
    vmovsd  (%rsi), %xmm2                     /* y[j] */
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     %r10, %rdx
    add     $8, %rsi
    dec     %rax
    jnz     .Lp2_tail_inner
    vmulsd  %xmm11, %xmm0, %xmm0              /* beta * sum */
    vmovsd  (%rbp,%r11,1), %xmm1              /* x[i] */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%r13,%r11,1), %xmm1              /* z[i] */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp,%r11,1)
    add     $8, %r11
    dec     %r9
    jnz     .Lp2_tail_cols
.Lp2_done:

/* ---------------- Phase 3: w += alpha * A * x ---------------- */
    mov     %r10, %rdi
    shr     $3, %rdi                          /* n */
    mov     %r10, %rax
    imul    %rdi, %rax                        /* 8 * n * n */
    lea     (%r14,%rax,1), %r11               /* one-past-the-end of A */
    mov     %r14, %r15                        /* current A row */
    mov     %rbx, %r9                         /* running w pointer */

.Lp3_rows:
    vxorpd  %ymm0, %ymm0, %ymm0               /* vector accumulator */
    vxorpd  %xmm1, %xmm1, %xmm1               /* scalar tail accumulator */
    mov     %r15, %rdx                        /* A pointer */
    mov     %rbp, %rcx                        /* x pointer */
    mov     %r10, %rax
    shr     $5, %rax                          /* B = n >> 2 */
    jz      .Lp3_tailprep
.Lp3_inner:
    vmovupd (%rdx), %ymm2                     /* A[i][j..j+3] */
    vmovupd (%rcx), %ymm3                     /* x[j..j+3] */
    vmulpd  %ymm3, %ymm2, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    add     $32, %rdx
    add     $32, %rcx
    dec     %rax
    jnz     .Lp3_inner
.Lp3_tailprep:
    mov     %r10, %r8
    shr     $3, %r8
    and     $3, %r8                           /* T = n & 3 */
    jz      .Lp3_red
.Lp3_tail:
    vmovsd  (%rdx), %xmm2                     /* A[i][j] */
    vmovsd  (%rcx), %xmm3                     /* x[j] */
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    add     $8, %rdx
    add     $8, %rcx
    dec     %r8
    jnz     .Lp3_tail
.Lp3_red:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm0, %xmm2, %xmm2               /* low128 = [s0+s2, s1+s3] */
    vhaddpd %xmm2, %xmm2, %xmm2               /* lane 0 = total dot product */
    vaddsd  %xmm1, %xmm2, %xmm2
    vmulsd  %xmm10, %xmm2, %xmm2              /* * alpha */
    vmovsd  (%r9), %xmm3                      /* w[i] */
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9)
    add     $8, %r9
    add     %r10, %r15
    cmp     %r11, %r15
    jne     .Lp3_rows

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   gemver, . - gemver
