/* call-id: 056211 */
/* void histogram(long n, const long *data, long nbins, long *hist)
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Strategy:
 *   1. Zero the output array.
 *   2. If nbins is small and n is large enough, use 4 private
 *      sub-histograms (3 of them on the stack) so that runs of equal
 *      (or nearby) bin indices do not serialize on store-to-load
 *      forwarding of the same counter.  Then reduce them into hist.
 *   3. Otherwise use a simple unrolled increment loop.
 */

    .text
    .globl  histogram
    .type   histogram, @function
    .p2align 4
histogram:
/* ---------------- zero hist[0..nbins-1] ---------------- */
    xorps   %xmm0, %xmm0
    mov     %rcx, %r9              /* write pointer            */
    mov     %rdx, %r8              /* nbins                    */
    mov     %rdx, %rax
    shr     $3, %rax               /* number of 64-byte blocks */
    jz      .Lzero_tail
    .p2align 4
.Lzero_blk:
    movups  %xmm0,   (%r9)
    movups  %xmm0, 16(%r9)
    movups  %xmm0, 32(%r9)
    movups  %xmm0, 48(%r9)
    add     $64, %r9
    dec     %rax
    jnz     .Lzero_blk
.Lzero_tail:
    and     $7, %r8
    jz      .Lchoose
    .p2align 4
.Lzero_one:
    movq    $0, (%r9)
    add     $8, %r9
    dec     %r8
    jnz     .Lzero_one

/* ---------------- choose code path ---------------- */
.Lchoose:
    cmp     $1024, %rdx            /* nbins too large -> simple   */
    ja      .Lsimple
    cmp     $16, %rdi
    jb      .Lsimple
    mov     %rdx, %rax
    shl     $2, %rax               /* 4*nbins (no overflow)       */
    cmp     %rax, %rdi             /* n < 4*nbins -> simple       */
    jb      .Lsimple

/* ---------------- multi-histogram path ---------------- */
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13

    lea     0(,%rdx,8), %r8        /* stride = nbins*8 bytes      */
    lea     (%r8,%r8,2), %rax      /* 3*stride                    */
    sub     %rax, %rsp
    and     $-32, %rsp
    mov     %rsp, %rbx             /* h1                          */
    lea     (%rbx,%r8), %r12       /* h2                          */
    lea     (%r12,%r8), %r13       /* h3                          */

    /* zero the 3*nbins scratch counters */
    xorps   %xmm0, %xmm0
    mov     %rbx, %r9
    lea     (%rdx,%rdx,2), %r10    /* 3*nbins qwords              */
    mov     %r10, %rax
    shr     $1, %rax
    jz      .Lzs_tail
    .p2align 4
.Lzs_loop:
    movups  %xmm0, (%r9)
    add     $16, %r9
    dec     %rax
    jnz     .Lzs_loop
.Lzs_tail:
    test    $1, %r10
    jz      .Lmain
    movq    $0, (%r9)

/* main accumulation loop: 4 elements per iteration, one per table */
.Lmain:
    mov     %rdi, %r11
    and     $3, %r11               /* leftover elements           */
    mov     %rdi, %rax
    shr     $2, %rax               /* iterations                  */
    jz      .Lm_tail
    .p2align 4
.Lm_loop:
    mov       (%rsi), %r8
    mov      8(%rsi), %r9
    mov     16(%rsi), %r10
    mov     24(%rsi), %rdi
    add     $32, %rsi
    incq    (%rcx,%r8,8)
    incq    (%rbx,%r9,8)
    incq    (%r12,%r10,8)
    incq    (%r13,%rdi,8)
    dec     %rax
    jnz     .Lm_loop

.Lm_tail:
    test    %r11, %r11
    jz      .Lreduce
    .p2align 4
.Lm_tail_loop:
    mov     (%rsi), %r8
    incq    (%rcx,%r8,8)
    add     $8, %rsi
    dec     %r11
    jnz     .Lm_tail_loop

/* hist[i] += h1[i] + h2[i] + h3[i] */
.Lreduce:
    xor     %rax, %rax
    .p2align 4
.Lred_loop:
    mov     (%rbx,%rax,8), %r8
    add     (%r12,%rax,8), %r8
    add     (%r13,%rax,8), %r8
    add     %r8, (%rcx,%rax,8)
    inc     %rax
    cmp     %rdx, %rax
    jb      .Lred_loop

    lea     -24(%rbp), %rsp
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

/* ---------------- simple path ---------------- */
    .p2align 4
.Lsimple:
    mov     %rdi, %r11
    and     $3, %r11
    mov     %rdi, %rax
    shr     $2, %rax
    jz      .Ls_tail
    .p2align 4
.Ls_loop:
    mov       (%rsi), %r8
    mov      8(%rsi), %r9
    mov     16(%rsi), %r10
    mov     24(%rsi), %rdi
    add     $32, %rsi
    incq    (%rcx,%r8,8)
    incq    (%rcx,%r9,8)
    incq    (%rcx,%r10,8)
    incq    (%rcx,%rdi,8)
    dec     %rax
    jnz     .Ls_loop
.Ls_tail:
    test    %r11, %r11
    jz      .Ls_done
    .p2align 4
.Ls_tail_loop:
    mov     (%rsi), %r8
    incq    (%rcx,%r8,8)
    add     $8, %rsi
    dec     %r11
    jnz     .Ls_tail_loop
.Ls_done:
    ret

    .size   histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
