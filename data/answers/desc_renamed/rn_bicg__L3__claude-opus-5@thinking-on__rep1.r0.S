/* call-id: 660179
 *
 * void fwd_bwd_apply(const double *w, double *g, const double *M,
 *                    long cols, double *h, const double *z, long rows)
 *
 *   g = M  * w        (rows elements)
 *   h = M' * z        (cols elements)
 *
 * M is rows x cols, column-major: M[j*rows + i] == M(i,j)
 * so column j is contiguous at M + j*rows.
 *
 * Strategy: zero g, then one pass over the columns.  For column j:
 *     g      += w[j] * col_j      (axpy)
 *     h[j]    = dot(col_j, z)     (dot product)
 * Both use the same loaded column data, so M is streamed only once.
 *
 * Register usage:
 *   rdi = w (advancing)   rsi = g (base)      rdx = M (current column)
 *   rcx = column counter  r8  = h (advancing) r9  = z (base)
 *   r10 = rows            r11 = scratch       rax = row index
 *   rbx = rows & ~7       rbp = rows*8
 */

    .text
    .globl fwd_bwd_apply
    .type  fwd_bwd_apply,@function
fwd_bwd_apply:
    push    %rbx
    push    %rbp

    movq    24(%rsp), %r10          /* rows (7th integer arg, on stack) */
    testq   %r10, %r10
    jle     .Ldone
    testq   %rcx, %rcx
    jle     .Ldone

    movq    %r10, %rbp
    shlq    $3, %rbp                /* rbp = rows * 8 (column stride in bytes) */
    movq    %r10, %rbx
    andq    $-8, %rbx               /* rbx = rows rounded down to multiple of 8 */

/* ---------------- zero g[0..rows-1] ---------------- */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
    testq   %rbx, %rbx
    jz      .Lzero1
.Lzero8:
    vmovupd %ymm0, (%rsi,%rax,8)
    vmovupd %ymm0, 32(%rsi,%rax,8)
    addq    $8, %rax
    cmpq    %rbx, %rax
    jl      .Lzero8
.Lzero1:
    cmpq    %r10, %rax
    jge     .Lcol
    vmovsd  %xmm0, (%rsi,%rax,8)
    incq    %rax
    jmp     .Lzero1

/* ---------------- loop over columns ---------------- */
.Lcol:
    vbroadcastsd (%rdi), %ymm0      /* ymm0 = w[j] replicated */
    vxorpd  %ymm1, %ymm1, %ymm1     /* dot accumulator A */
    vxorpd  %ymm6, %ymm6, %ymm6     /* dot accumulator B */
    xorq    %rax, %rax

    testq   %rbx, %rbx
    jz      .Lafter8
.L8:
    vmovupd (%rdx,%rax,8), %ymm2            /* col[i..i+3]   */
    vmovupd 32(%rdx,%rax,8), %ymm3          /* col[i+4..i+7] */

    vmulpd  %ymm0, %ymm2, %ymm4             /* w[j]*col */
    vmulpd  %ymm0, %ymm3, %ymm5
    vaddpd  (%rsi,%rax,8), %ymm4, %ymm4     /* += g */
    vaddpd  32(%rsi,%rax,8), %ymm5, %ymm5
    vmovupd %ymm4, (%rsi,%rax,8)
    vmovupd %ymm5, 32(%rsi,%rax,8)

    vmulpd  (%r9,%rax,8), %ymm2, %ymm2      /* col*z */
    vmulpd  32(%r9,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm6, %ymm6

    addq    $8, %rax
    cmpq    %rbx, %rax
    jl      .L8

.Lafter8:
    vaddpd  %ymm6, %ymm1, %ymm1

    /* one 4-wide block if it fits */
    leaq    4(%rax), %r11
    cmpq    %r10, %r11
    jg      .Lreduce
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm4
    vaddpd  (%rsi,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rsi,%rax,8)
    vmulpd  (%r9,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %rax

.Lreduce:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1             /* xmm1[0] = partial dot */

.Ltail1:
    cmpq    %r10, %rax
    jge     .Lstoreh
    vmovsd  (%rdx,%rax,8), %xmm2            /* col[i] */
    vmulsd  %xmm0, %xmm2, %xmm4
    vaddsd  (%rsi,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi,%rax,8)
    vmulsd  (%r9,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %rax
    jmp     .Ltail1

.Lstoreh:
    vmovsd  %xmm1, (%r8)                    /* h[j] */
    addq    $8, %rdi                        /* ++w  */
    addq    $8, %r8                         /* ++h  */
    addq    %rbp, %rdx                      /* next column */
    decq    %rcx
    jnz     .Lcol

.Ldone:
    vzeroupper
    pop     %rbp
    pop     %rbx
    ret

    .size   fwd_bwd_apply,.-fwd_bwd_apply
    .section .note.GNU-stack,"",@progbits
