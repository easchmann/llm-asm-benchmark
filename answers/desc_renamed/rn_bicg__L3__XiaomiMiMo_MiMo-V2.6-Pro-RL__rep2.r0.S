/*
 * fwd_bwd_apply(const double *w, double *g, const double *M,
 *               long cols, double *h, const double *z, long rows)
 *
 *   g = M * w       (rows x cols column-major matrix M,
 *   h = M^T * z      w,h: cols-long, z,g: rows-long)
 *
 * System V AMD64 ABI:
 *   rdi = w, rsi = g, rdx = M, rcx = cols, r8 = h, r9 = z, 16(%rbp) = rows
 *
 * Algorithm: for every column j of M
 *      g += M[:,j] * w[j]
 *      h[j] = dot(M[:,j], z)
 *   (g is zeroed once up front).  Rows are processed 8 at a time with
 *   256-bit vector instructions, then an optional 4-wide block, then a
 *   scalar tail of 0..3 elements.  The dot product uses two accumulators
 *   to shorten the dependency chain and is reduced horizontally at the
 *   end of the column.
 *
 * Uses only SSE2/AVX (any AVX2-capable CPU runs it), no calls.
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
    pushq   %r14
    pushq   %r15

    movq    16(%rbp), %r15              /* r15 = rows */

    /* ---- split rows into 8-wide, 4-wide and scalar parts (done once) ---- */
    movq    %r15, %r13
    shrq    $3, %r13                    /* r13 = rows / 8          */
    movq    %r15, %r14
    andq    $7, %r14					/* r14 = rows % 8          */
    movq    %r14, %r12
    shrq    $2, %r12                    /* r12 = 0 or 1  (4-wide)  */
    andq    $3, %r14                    /* r14 = 0..3   (scalar)   */

    /* =========================== g = 0 =========================== */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rsi, %r10                  /* g cursor                */
    movq    %r13, %r11
    testq   %r11, %r11
    je      .Lz8_done
.Lz8:
    vmovupd %ymm0, (%r10)
    vmovupd %ymm0, 32(%r10)
    addq    $64, %r10
    decq    %r11
    jnz     .Lz8
.Lz8_done:

    testq   %r12, %r12
    je      .Lz4_done
    vmovupd %ymm0, (%r10)
    addq    $32, %r10
.Lz4_done:

    movq    %r14, %r11
    testq   %r11, %r11
    je      .Lzs_done
.Lzs:
    vmovsd  %xmm0, (%r10)
    addq    $8, %r10
    decq    %r11
    jnz     .Lzs
.Lzs_done:

    /* ========================= column loop ======================== */
    /* rdi = w cursor, r8 = h cursor, rdx = M cursor (runs on by rows),
       rsi = g base, r9 = z base, rcx = cols counter                     */
.Lcol:
    vbroadcastsd (%rdi), %ymm15         /* ymm15 = w[j] (all lanes)      */

    movq    %rsi, %r10                  /* g cursor                      */
    movq    %r9,  %rbx                  /* z cursor                      */
    vxorpd  %ymm14, %ymm14, %ymm14      /* dot accumulator 0             */
    vxorpd  %ymm13, %ymm13, %ymm13      /* dot accumulator 1             */

    /* ---- 8 elements per iteration ---- */
    movq    %r13, %r11
    testq   %r11, %r11
    je      .Ln8_done
.Ln8:
    vmovupd (%rdx),      %ymm0          /* M[i..i+3]                     */
    vmovupd 32(%rdx),    %ymm1          /* M[i+4..i+7]                   */
    vmovupd (%rbx),      %ymm2          /* z[i..i+3]                     */
    vmovupd 32(%rbx),    %ymm3          /* z[i+4..i+7]                   */
    vmulpd  %ymm2, %ymm0, %ymm2
    vmulpd  %ymm3, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm14, %ymm14
    vaddpd  %ymm3, %ymm13, %ymm13
    vmovupd (%r10),      %ymm4          /* g[i..i+3]                     */
    vmovupd 32(%r10),    %ymm5          /* g[i+4..i+7]                   */
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vmovupd %ymm0, (%r10)
    vmovupd %ymm1, 32(%r10)
    addq    $64, %rdx
    addq    $64, %r10
    addq    $64, %rbx
    decq    %r11
    jnz     .Ln8
.Ln8_done:

    /* ---- optional 4-doubles block ---- */
    testq   %r12, %r12
    je      .Ln4_done
    vmovupd (%rdx), %ymm0
    vmovupd (%rbx), %ymm2
    vmulpd  %ymm2, %ymm0, %ymm2
    vaddpd  %ymm2, %ymm14, %ymm14
    vmovupd (%r10), %ymm4
    vmulpd  %ymm15, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%r10)
    addq    $32, %rdx
    addq    $32, %r10
    addq    $32, %rbx
.Ln4_done:

    /* ---- scalar tail (0..3 elements) ---- */
    movq    %r14, %r11
    testq   %r11, %r11
    je      .Ltail_done
.Ltail:
    vmovsd  (%rdx), %xmm0               /* M[i]                          */
    vmovsd  (%rbx), %xmm1               /* z[i]                          */
    vmovsd  (%r10), %xmm2               /* g[i]                          */
    vmulsd  %xmm1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm14, %xmm14       /* -> lane 0 of dot accumulator  */
    vmulsd  %xmm15, %xmm0, %xmm0        /* row lane 0 holds w[j]         */
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10)
    addq    $8, %rdx
    addq    $8, %r10
    addq    $8, %rbx
    decq    %r11
    jnz     .Ltail
.Ltail_done:

    /* ---- reduce dot product and store h[j] ---- */
    vaddpd      %ymm13, %ymm14, %ymm14
    vextractf128 $1, %ymm14, %xmm13
    vaddpd      %xmm13, %xmm14, %xmm14  /* [a+c , b+d]                   */
    vpermilpd   $1, %xmm14, %xmm13      /* swap halves                   */
    vaddsd      %xmm13, %xmm14, %xmm14  /* a+c+b+d                       */
    vmovsd      %xmm14, (%r8)

    addq    $8, %rdi                    /* w  cursor                     */
    addq    $8, %r8                     /* h  cursor                     */
    /* rdx already advanced by rows*8                                   */
    decq    %rcx
    jnz     .Lcol

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   fwd_bwd_apply, .-fwd_bwd_apply

    .section .note.GNU-stack,"",@progbits
