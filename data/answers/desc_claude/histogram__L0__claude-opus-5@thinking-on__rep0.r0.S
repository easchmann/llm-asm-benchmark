/* histogram: void histogram(long n, const long *data, long nbins, long *hist)
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Two strategies:
 *   - small nbins and enough data: 4 private sub-histograms on the stack
 *     (breaks the store-to-load-forwarding dependency chain when many
 *     elements fall into the same bin), then horizontally summed into hist.
 *   - otherwise: direct increments into hist.
 * Only SSE2 is used, so no vzeroupper is required.
 */

    .text
    .globl  histogram
    .type   histogram, @function

histogram:
    cmpq    $256, %rdx              /* 4 copies * 256 bins * 8 B = 8 KiB max */
    ja      .Lsimple
    cmpq    $32, %rdi               /* not worth the setup for tiny n */
    jb      .Lsimple

/* ---------------- multi-copy path ---------------- */
.Lmulti:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdx, %r14              /* r14 = nbins */

    leaq    3(%rdx), %rax
    andq    $-4, %rax               /* bins rounded up to multiple of 4 */
    shlq    $3, %rax                /* rax = bytes per copy (mult. of 32) */
    movq    %rax, %rdx
    shlq    $2, %rdx                /* rdx = total bytes (4 copies) */

    subq    %rdx, %rsp
    andq    $-32, %rsp              /* 32-byte aligned scratch */

    movq    %rsp, %r8               /* base of copy 0 */
    leaq    (%r8,%rax), %r9         /* copy 1 */
    leaq    (%r9,%rax), %r10        /* copy 2 */
    leaq    (%r10,%rax), %r11       /* copy 3 */

    /* zero the whole scratch area (size is a multiple of 32 bytes) */
    pxor    %xmm0, %xmm0
    movq    %r8, %rbx
    leaq    (%r8,%rdx), %r12
.Lzl:
    movdqu  %xmm0, (%rbx)
    movdqu  %xmm0, 16(%rbx)
    addq    $32, %rbx
    cmpq    %r12, %rbx
    jb      .Lzl

    /* end pointers */
    movq    %rdi, %rax
    andq    $-4, %rax
    leaq    (%rsi,%rax,8), %r15     /* end of 4-wide part */
    leaq    (%rsi,%rdi,8), %rdi     /* end of data */

    cmpq    %r15, %rsi
    jae     .Lmtail
.Lm4:
    movq    (%rsi), %rax
    movq    8(%rsi), %rbx
    movq    16(%rsi), %r12
    movq    24(%rsi), %r13
    addq    $32, %rsi
    incq    (%r8,%rax,8)
    incq    (%r9,%rbx,8)
    incq    (%r10,%r12,8)
    incq    (%r11,%r13,8)
    cmpq    %r15, %rsi
    jb      .Lm4
.Lmtail:
    cmpq    %rdi, %rsi
    jae     .Lsum
.Lm1:
    movq    (%rsi), %rax
    addq    $8, %rsi
    incq    (%r8,%rax,8)
    cmpq    %rdi, %rsi
    jb      .Lm1

/* combine the four copies into hist */
.Lsum:
    xorl    %eax, %eax
    movq    %r14, %rdx
    andq    $-2, %rdx               /* pairs of bins */
    je      .Lsumtail
.Lsumv:
    movdqu  (%r8,%rax,8), %xmm0
    movdqu  (%r9,%rax,8), %xmm1
    movdqu  (%r10,%rax,8), %xmm2
    movdqu  (%r11,%rax,8), %xmm3
    paddq   %xmm1, %xmm0
    paddq   %xmm3, %xmm2
    paddq   %xmm2, %xmm0
    movdqu  %xmm0, (%rcx,%rax,8)
    addq    $2, %rax
    cmpq    %rdx, %rax
    jb      .Lsumv
.Lsumtail:
    cmpq    %r14, %rax
    jae     .Lepi
.Lsums:
    movq    (%r8,%rax,8), %rdx
    addq    (%r9,%rax,8), %rdx
    addq    (%r10,%rax,8), %rdx
    addq    (%r11,%rax,8), %rdx
    movq    %rdx, (%rcx,%rax,8)
    incq    %rax
    cmpq    %r14, %rax
    jb      .Lsums

.Lepi:
    movq    -8(%rbp), %rbx
    movq    -16(%rbp), %r12
    movq    -24(%rbp), %r13
    movq    -32(%rbp), %r14
    movq    -40(%rbp), %r15
    movq    %rbp, %rsp
    popq    %rbp
    ret

/* ---------------- direct path ---------------- */
.Lsimple:
    /* zero hist[0..nbins-1] */
    pxor    %xmm0, %xmm0
    xorl    %eax, %eax
    movq    %rdx, %r8
    andq    $-4, %r8
    je      .Lszt
.Lszl:
    movdqu  %xmm0, (%rcx,%rax,8)
    movdqu  %xmm0, 16(%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r8, %rax
    jb      .Lszl
.Lszt:
    cmpq    %rdx, %rax
    jae     .Lsmain
.Lsztl:
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdx, %rax
    jb      .Lsztl

.Lsmain:
    movq    %rdi, %r8
    andq    $-4, %r8
    xorl    %eax, %eax
    je      .Lsmt
.Lsml:
    movq    (%rsi,%rax,8), %rdx
    movq    8(%rsi,%rax,8), %r9
    movq    16(%rsi,%rax,8), %r10
    movq    24(%rsi,%rax,8), %r11
    incq    (%rcx,%rdx,8)
    incq    (%rcx,%r9,8)
    incq    (%rcx,%r10,8)
    incq    (%rcx,%r11,8)
    addq    $4, %rax
    cmpq    %r8, %rax
    jb      .Lsml
.Lsmt:
    cmpq    %rdi, %rax
    jae     .Lsdone
.Lsmtl:
    movq    (%rsi,%rax,8), %rdx
    incq    (%rcx,%rdx,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lsmtl
.Lsdone:
    ret

    .size   histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
