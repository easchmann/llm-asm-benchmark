/*
 * fwd_bwd_apply(const double *w, double *g, const double *M,
 *               long cols, double *h, const double *z, long rows)
 *
 *     g = M    * w      (g : rows elements)
 *     h = M^T  * z      (h : cols elements)
 *
 * M is rows x cols, column-major:  M[i,j] == M[j*rows + i],  w,h: cols, z,g: rows.
 *
 * System V AMD64:
 *      rdi = w   rsi = g   rdx = M   rcx = cols
 *      r8  = h   r9  = z   16(%rbp) = rows
 *
 * Algorithm (per column j of M):
 *      g[0..rows-1] += w[j] * M[j*rows .. j*rows+rows-1]
 *      h[j]         = sum_i z[i] * M[j*rows+i]
 * g is zeroed once up front.  Straightforward, single-path scalar
 * (SSE2) implementation - no row splitting, no width mixing.
 */

    .text
    .globl  fwd_bwd_apply
    .type   fwd_bwd_apply, @function

fwd_bwd_apply:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    movq    16(%rbp), %r12          /* r12 = rows (rows >= 1)        */
    movq    %r9,      %rbx          /* rbx = z base                  */

    /* ---------------- g = 0 (rows elements) ---------------------- */
    xorpd   %xmm0, %xmm0
    movq    %rsi, %r10              /* g cursor                      */
    movq    %r12, %r11              /* rows >= 1 counter             */
.Lz:
    movsd   %xmm0, (%r10)
    addq    $8, %r10
    decq    %r11
    jnz     .Lz

    /* ---------------- column loop (cols >= 1) ------------------- */
.Lcol:
    movsd   (%rdi), %xmm7           /* xmm7 = w[j]                    */
    movq    %rsi, %r10              /* g cursor  (base each column)   */
    movq    %rbx, %r13              /* z cursor  (base each column)   */
    xorpd   %xmm6, %xmm6            /* dot = 0                        */
    movq    %r12, %r11              /* rows >= 1 counter              */

.Lrow:
    movsd   (%rdx), %xmm0           /* M[j*rows+i]                    */
    movsd   (%r13), %xmm1           /* z[i]                           */
    movsd   (%r10), %xmm2           /* g[i]                           */
    movapd  %xmm0, %xmm3            /* copy of M[i]                   */
    mulsd   %xmm1, %xmm3            /* z[i] * M[i]                    */
    addsd   %xmm3, %xmm6            /* dot   += z[i] * M[i]           */
    mulsd   %xmm7, %xmm0            /* w[j] * M[i]                    */
    addsd   %xmm2, %xmm0            /* g[i] + w[j]*M[i]               */
    movsd   %xmm0, (%r10)           /* store g[i]                     */
    addq    $8, %rdx                /* next M element                 */
    addq    $8, %r13                /* next z element                 */
    addq    $8, %r10                /* next g element                 */
    decq    %r11
    jnz     .Lrow

    movsd   %xmm6, (%r8)            /* h[j] = dot(z, M[:,j])          */
    addq    $8, %rdi                /* next w element                 */
    addq    $8, %r8                 /* next h element                 */
    decq    %rcx
    jnz     .Lcol

    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   fwd_bwd_apply, .-fwd_bwd_apply

    .section .note.GNU-stack,"",@progbits
