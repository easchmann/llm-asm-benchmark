/* void fwd_bwd_apply(const double *w, double *g, const double *M, long cols,
 *                    double *h, const double *z, long rows)
 *
 *   rdi = w        rsi = g        rdx = M        rcx = cols
 *   r8  = h        r9  = z        [rsp+8] = rows
 *
 * Computes g = M * w  and  h = M^T * z  (M is rows x cols, column-major).
 * Single pass over M: for each column j,
 *     g[i]  += M[j*rows+i] * w[j]        (vectorized over i)
 *     h[j]   = dot( M[j*rows+..], z )
 * Uses only SSE2/AVX instructions (no AVX-512, no FMA).
 */

    .text
    .globl  fwd_bwd_apply
    .type   fwd_bwd_apply, @function
fwd_bwd_apply:
    push    %rbx
    mov     16(%rsp), %r10          /* r10 = rows */

    mov     %r10, %rbx
    and     $-4, %rbx
    shl     $3, %rbx                /* rbx = (rows & -4) * 8  (vector byte bound) */
    mov     %r10, %r11
    shl     $3, %r11                /* r11 = rows * 8         (column byte stride) */

    /* ---- g[0..rows-1] = 0 ---- */
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %eax, %eax              /* byte offset */
.Lzero_vec:
    cmp     %rbx, %rax
    jae     .Lzero_tail
    vmovupd %ymm0, (%rsi,%rax)
    add     $32, %rax
    jmp     .Lzero_vec
.Lzero_tail:
    cmp     %r11, %rax
    jae     .Lzero_done
    vmovsd  %xmm0, (%rsi,%rax)
    add     $8, %rax
    jmp     .Lzero_tail
.Lzero_done:

    /* ---- main pass over columns of M ----
       rdx walks columns, rdi walks w, r8 walks h, rcx counts columns down */
.Lcol_loop:
    vbroadcastsd (%rdi), %ymm3      /* ymm3 = w[j] in all lanes */
    vxorpd  %ymm4, %ymm4, %ymm4     /* dot-product accumulator for h[j] */
    xor     %eax, %eax              /* row byte offset */

.Lrow_vec:                          /* 4 doubles per iteration */
    cmp     %rbx, %rax
    jae     .Lreduce
    vmovupd (%rdx,%rax), %ymm0      /* m  = M[j*rows + i .. i+3]   */
    vmulpd  %ymm3, %ymm0, %ymm2     /* m * w[j]                    */
    vaddpd  (%rsi,%rax), %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rax)      /* g[i..i+3] += m * w[j]       */
    vmulpd  (%r9,%rax), %ymm0, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4     /* acc += m * z[i..i+3]        */
    add     $32, %rax
    jmp     .Lrow_vec

.Lreduce:                           /* horizontal sum of ymm4 into xmm4 low */
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

.Lrow_tail:                         /* remaining rows & (-4) */
    cmp     %r11, %rax
    jae     .Lh_store
    vmovsd  (%rdx,%rax), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm2     /* m * w[j] */
    vaddsd  (%rsi,%rax), %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%rax)      /* g[i] += m * w[j] */
    vmulsd  (%r9,%rax), %xmm0, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4     /* acc += m * z[i] */
    add     $8, %rax
    jmp     .Lrow_tail

.Lh_store:
    vmovsd  %xmm4, (%r8)            /* h[j] = dot(column j, z) */
    add     $8, %rdi                /* &w[j+1]  */
    add     $8, %r8                 /* &h[j+1]  */
    add     %r11, %rdx              /* next column of M */
    dec     %rcx
    jnz     .Lcol_loop

    vzeroupper
    pop     %rbx
    ret
    .size   fwd_bwd_apply, .-fwd_bwd_apply

    .section .note.GNU-stack,"",@progbits
