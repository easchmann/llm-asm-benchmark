/* call-id: 774713 */
/* void histogram(long n, const long *data, long nbins, long *hist)
 *
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Strategy:
 *   - For small nbins (<= 512) and a reasonably large n, use 4 private
 *     histogram copies on the stack so that four read-modify-write chains
 *     can proceed in parallel (avoids the store-to-load forwarding
 *     serialization when many inputs fall into the same bin), then merge
 *     the four copies into hist with SSE2.
 *   - Otherwise fall back to a simple zero-then-count loop.
 */

    .text
    .globl  histogram
    .type   histogram, @function
    .p2align 4
histogram:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx                    /* saved rbx at -8(%rbp)   */
    movq    %rcx, %rbx              /* rbx = hist              */
    pushq   %rdx                    /* nbins saved at -16(%rbp)*/

    cmpq    $512, %rdx
    ja      .Lsimple
    cmpq    $64, %rdi
    jb      .Lsimple

/* ---------------- multi-buffer path ---------------- */

    leaq    63(,%rdx,8), %rax
    andq    $-64, %rax              /* sz = roundup(nbins*8, 64) */
    movq    %rax, %r11              /* r11 = sz                  */
    shlq    $2, %rax                /* total = 4*sz              */
    subq    %rax, %rsp
    andq    $-64, %rsp
    movq    %rsp, %rcx              /* buf0 */
    leaq    (%rcx,%r11), %r8        /* buf1 */
    leaq    (%r8,%r11), %r9         /* buf2 */
    leaq    (%r9,%r11), %r10        /* buf3 */

    /* zero [rcx, rcx+total) ; total is a nonzero multiple of 64 */
    xorps   %xmm0, %xmm0
    movq    %rcx, %rdx
    leaq    (%rcx,%rax), %rax       /* end pointer */
    .p2align 4
.Lz4:
    movaps  %xmm0, 0(%rdx)
    movaps  %xmm0, 16(%rdx)
    movaps  %xmm0, 32(%rdx)
    movaps  %xmm0, 48(%rdx)
    addq    $64, %rdx
    cmpq    %rax, %rdx
    jb      .Lz4

    /* main counting loop, 4 elements per iteration, one per buffer */
    movq    %rdi, %r11
    shrq    $2, %r11                /* number of groups (>= 16)  */
    .p2align 4
.Lloop4:
    movq    0(%rsi), %rax
    movq    8(%rsi), %rdx
    incq    (%rcx,%rax,8)
    movq    16(%rsi), %rax
    incq    (%r8,%rdx,8)
    movq    24(%rsi), %rdx
    incq    (%r9,%rax,8)
    incq    (%r10,%rdx,8)
    addq    $32, %rsi
    decq    %r11
    jnz     .Lloop4

    andq    $3, %rdi                /* leftover elements */
    jz      .Lmerge
    .p2align 4
.Lmtail_in:
    movq    (%rsi), %rax
    incq    (%rcx,%rax,8)
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lmtail_in

    /* merge the four buffers into hist */
.Lmerge:
    movq    -16(%rbp), %r11         /* nbins */
    xorl    %eax, %eax
    subq    $2, %r11
    jb      .Lm1
    .p2align 4
.Lmloop:
    movdqa  (%rcx,%rax), %xmm0
    movdqa  (%r8,%rax), %xmm1
    movdqa  (%r9,%rax), %xmm2
    movdqa  (%r10,%rax), %xmm3
    paddq   %xmm1, %xmm0
    paddq   %xmm3, %xmm2
    paddq   %xmm2, %xmm0
    movdqu  %xmm0, (%rbx,%rax)
    addq    $16, %rax
    subq    $2, %r11
    jae     .Lmloop
.Lm1:
    addq    $2, %r11
    jz      .Ldone
    movq    (%rcx,%rax), %rdx
    addq    (%r8,%rax), %rdx
    addq    (%r9,%rax), %rdx
    addq    (%r10,%rax), %rdx
    movq    %rdx, (%rbx,%rax)
    jmp     .Ldone

/* ---------------- simple path ---------------- */
    .p2align 4
.Lsimple:
    /* zero hist[0..nbins-1] */
    xorps   %xmm0, %xmm0
    movq    %rbx, %r8
    movq    %rdx, %rax
    subq    $8, %rax
    jb      .Lzs_rest
    .p2align 4
.Lzs_loop:
    movups  %xmm0, 0(%r8)
    movups  %xmm0, 16(%r8)
    movups  %xmm0, 32(%r8)
    movups  %xmm0, 48(%r8)
    addq    $64, %r8
    subq    $8, %rax
    jae     .Lzs_loop
.Lzs_rest:
    addq    $8, %rax
    jz      .Lsmain
    .p2align 4
.Lzs_tail:
    movq    $0, (%r8)
    addq    $8, %r8
    decq    %rax
    jnz     .Lzs_tail

.Lsmain:
    movq    %rdi, %rax
    shrq    $2, %rax
    jz      .Lstail_chk
    .p2align 4
.Lsloop:
    movq    0(%rsi), %r8
    movq    8(%rsi), %r9
    movq    16(%rsi), %r10
    movq    24(%rsi), %r11
    incq    (%rbx,%r8,8)
    incq    (%rbx,%r9,8)
    incq    (%rbx,%r10,8)
    incq    (%rbx,%r11,8)
    addq    $32, %rsi
    decq    %rax
    jnz     .Lsloop
.Lstail_chk:
    andq    $3, %rdi
    jz      .Ldone
    .p2align 4
.Lstail:
    movq    (%rsi), %r8
    incq    (%rbx,%r8,8)
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lstail

.Ldone:
    movq    -8(%rbp), %rbx
    movq    %rbp, %rsp
    popq    %rbp
    ret

    .size   histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
