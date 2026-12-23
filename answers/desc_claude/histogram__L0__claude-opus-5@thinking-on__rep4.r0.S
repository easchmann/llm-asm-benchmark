/* histogram: void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64:
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Strategy:
 *   - zero hist with SSE2 stores
 *   - if nbins is small and n is large enough, use 4 partial histograms
 *     (hist itself + 3 temporaries on the stack) so that increments to the
 *     same bin in neighbouring elements do not serialize on store-to-load
 *     forwarding; merge the partials at the end.
 *   - otherwise use a single histogram with a 4x unrolled loop.
 */

    .text
    .globl  histogram
    .type   histogram,@function
    .align  16
histogram:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13

/* ---------------- zero hist[0..nbins-1] ---------------- */
    pxor    %xmm0,%xmm0
    mov     %rcx,%rax               /* write pointer */
    mov     %rdx,%r8                /* bins remaining */
    cmp     $4,%r8
    jb      .Lz_small
    .align  16
.Lz4:
    movups  %xmm0,(%rax)
    movups  %xmm0,16(%rax)
    add     $32,%rax
    sub     $4,%r8
    cmp     $4,%r8
    jae     .Lz4
.Lz_small:
    test    %r8,%r8
    jz      .Lz_done
.Lz1:
    movq    %xmm0,(%rax)
    add     $8,%rax
    dec     %r8
    jnz     .Lz1
.Lz_done:

/* ---------------- choose code path ---------------- */
    cmp     $512,%rdx               /* nbins too large -> no stack copies */
    ja      .Lsimple
    cmp     $64,%rdi                /* too few elements -> not worth it */
    jb      .Lsimple
    mov     %rdx,%rax
    shl     $2,%rax                 /* 4*nbins (<= 2048, no overflow) */
    cmp     %rax,%rdi
    jb      .Lsimple

/* ---------------- 4-way partial histogram path ---------------- */
    mov     %rsp,%rbp               /* save stack pointer */
    mov     %rdx,%rax
    shl     $3,%rax                 /* bytes per partial histogram */
    lea     (%rax,%rax,2),%r12      /* 3 * bytes */
    sub     %r12,%rsp
    and     $-32,%rsp
    mov     %rsp,%r8                /* h1 */
    lea     (%r8,%rax),%r9          /* h2 */
    lea     (%r9,%rax),%r10         /* h3 */

    /* zero the three stack histograms */
    pxor    %xmm0,%xmm0
    mov     %r8,%rbx
    mov     %r12,%r13
    .align  16
.Lpz16:
    cmp     $16,%r13
    jb      .Lpz8
    movaps  %xmm0,(%rbx)
    add     $16,%rbx
    sub     $16,%r13
    jmp     .Lpz16
.Lpz8:
    test    %r13,%r13
    jz      .Lpz_done
    movq    %xmm0,(%rbx)            /* at most one 8-byte tail */
.Lpz_done:

    mov     %rdi,%r11
    and     $-4,%r11
    lea     (%rsi,%r11,8),%r11      /* end of 4-element blocks */
    cmp     %rsi,%r11
    je      .Lp_tail
    .align  16
.Lploop:
    mov     (%rsi),%rax
    mov     8(%rsi),%rbx
    mov     16(%rsi),%r12
    mov     24(%rsi),%r13
    incq    (%rcx,%rax,8)
    incq    (%r8,%rbx,8)
    incq    (%r9,%r12,8)
    incq    (%r10,%r13,8)
    add     $32,%rsi
    cmp     %rsi,%r11
    jne     .Lploop
.Lp_tail:
    and     $3,%rdi
    jz      .Lmerge
.Lpt1:
    mov     (%rsi),%rax
    incq    (%rcx,%rax,8)
    add     $8,%rsi
    dec     %rdi
    jnz     .Lpt1

/* ---------------- merge partials into hist ---------------- */
.Lmerge:
    mov     %rdx,%r11               /* bins remaining */
    xor     %rax,%rax               /* bin index */
    .align  16
.Lm2:
    cmp     $2,%r11
    jb      .Lm1
    movdqu  (%r8,%rax,8),%xmm0
    movdqu  (%r9,%rax,8),%xmm1
    movdqu  (%r10,%rax,8),%xmm2
    movdqu  (%rcx,%rax,8),%xmm3
    paddq   %xmm1,%xmm0
    paddq   %xmm2,%xmm3
    paddq   %xmm3,%xmm0
    movdqu  %xmm0,(%rcx,%rax,8)
    add     $2,%rax
    sub     $2,%r11
    jmp     .Lm2
.Lm1:
    test    %r11,%r11
    jz      .Lm_done
    mov     (%r8,%rax,8),%rbx
    add     (%r9,%rax,8),%rbx
    add     (%r10,%rax,8),%rbx
    add     %rbx,(%rcx,%rax,8)
.Lm_done:
    mov     %rbp,%rsp               /* release stack scratch */
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

/* ---------------- single histogram path ---------------- */
    .align  16
.Lsimple:
    mov     %rdi,%r11
    and     $-4,%r11
    lea     (%rsi,%r11,8),%r11
    cmp     %rsi,%r11
    je      .Ls_tail
    .align  16
.Lsloop:
    mov     (%rsi),%rax
    mov     8(%rsi),%rbx
    mov     16(%rsi),%r12
    mov     24(%rsi),%r13
    incq    (%rcx,%rax,8)
    incq    (%rcx,%rbx,8)
    incq    (%rcx,%r12,8)
    incq    (%rcx,%r13,8)
    add     $32,%rsi
    cmp     %rsi,%r11
    jne     .Lsloop
.Ls_tail:
    and     $3,%rdi
    jz      .Ls_done
.Lst1:
    mov     (%rsi),%rax
    incq    (%rcx,%rax,8)
    add     $8,%rsi
    dec     %rdi
    jnz     .Lst1
.Ls_done:
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   histogram,.-histogram
    .section .note.GNU-stack,"",@progbits
