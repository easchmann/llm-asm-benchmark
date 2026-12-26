/* histogram: void histogram(long n, const long *data, long nbins, long *hist)
 *
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Strategy:
 *   - zero hist
 *   - if nbins is small (<= 512) and n is large enough, use 4 private
 *     histograms (hist itself + 3 scratch copies on the stack) so that
 *     repeated hits on the same bin form 4 independent store-forwarding
 *     chains instead of one; then merge with AVX2.
 *   - otherwise use a simple 4x unrolled scalar accumulation loop.
 */

    .text
    .globl  histogram
    .type   histogram, @function
    .p2align 4
histogram:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r8               /* r8  = n      */
    mov     %rsi, %r9               /* r9  = data   */
    /* rdx = nbins, rcx = hist */

/* ------------------------------------------------------------------ */
/* zero hist[0 .. nbins-1]                                            */
/* ------------------------------------------------------------------ */
    pxor    %xmm0, %xmm0
    mov     %rcx, %r10
    mov     %rdx, %r11
    shr     $3, %r11                /* 64-byte blocks */
    jz      .Lz_tail
.Lz_blk:
    movdqu  %xmm0, (%r10)
    movdqu  %xmm0, 16(%r10)
    movdqu  %xmm0, 32(%r10)
    movdqu  %xmm0, 48(%r10)
    add     $64, %r10
    dec     %r11
    jnz     .Lz_blk
.Lz_tail:
    mov     %rdx, %r11
    and     $7, %r11
    jz      .Lz_done
.Lz_one:
    movq    $0, (%r10)
    add     $8, %r10
    dec     %r11
    jnz     .Lz_one
.Lz_done:

    test    %r8, %r8
    jle     .Lepilogue

    cmp     $512, %rdx
    ja      .Lsimple
    cmp     $16, %r8
    jb      .Lsimple

/* ------------------------------------------------------------------ */
/* multi-copy path                                                     */
/* ------------------------------------------------------------------ */
    mov     %rdx, %rax
    shl     $3, %rax                /* bytes per copy (<= 4096)       */
    lea     (%rax,%rax,2), %r12     /* 3 copies                       */
    add     $64, %r12               /* slack for alignment            */
    sub     %r12, %rsp
    and     $-32, %rsp
    mov     %rsp, %r13              /* p1 */
    lea     (%r13,%rax), %r14       /* p2 */
    lea     (%r14,%rax), %r15       /* p3 */

    /* zero the 3*nbins scratch longs */
    lea     (%rdx,%rdx,2), %rbx     /* 3*nbins elements */
    pxor    %xmm0, %xmm0
    mov     %r13, %r10
    mov     %rbx, %r11
    shr     $3, %r11
    jz      .Lz2_tail
.Lz2_blk:
    movdqu  %xmm0, (%r10)
    movdqu  %xmm0, 16(%r10)
    movdqu  %xmm0, 32(%r10)
    movdqu  %xmm0, 48(%r10)
    add     $64, %r10
    dec     %r11
    jnz     .Lz2_blk
.Lz2_tail:
    mov     %rbx, %r11
    and     $7, %r11
    jz      .Lz2_done
.Lz2_one:
    movq    $0, (%r10)
    add     $8, %r10
    dec     %r11
    jnz     .Lz2_one
.Lz2_done:

    mov     %r8, %rdi
    and     $3, %rdi                /* tail element count */
    mov     %r8, %rbx
    shr     $2, %rbx                /* block count (>= 4) */

    .p2align 4
.Lm_loop:
    mov     (%r9), %rax
    mov     8(%r9), %rsi
    mov     16(%r9), %r10
    mov     24(%r9), %r11
    addq    $1, (%rcx,%rax,8)
    addq    $1, (%r13,%rsi,8)
    addq    $1, (%r14,%r10,8)
    addq    $1, (%r15,%r11,8)
    add     $32, %r9
    dec     %rbx
    jnz     .Lm_loop

    test    %rdi, %rdi
    jz      .Lmerge
.Lm_tail:
    mov     (%r9), %rax
    addq    $1, (%rcx,%rax,8)
    add     $8, %r9
    dec     %rdi
    jnz     .Lm_tail

/* ---- merge the four partial histograms ---- */
.Lmerge:
    xor     %rax, %rax
    mov     %rdx, %rbx
    shr     $2, %rbx
    jz      .Lmerge_scalar
    .p2align 4
.Lmerge_vec:
    vmovdqu (%rcx,%rax,8), %ymm0
    vmovdqu (%r14,%rax,8), %ymm1
    vpaddq  (%r13,%rax,8), %ymm0, %ymm0
    vpaddq  (%r15,%rax,8), %ymm1, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vmovdqu %ymm0, (%rcx,%rax,8)
    add     $4, %rax
    dec     %rbx
    jnz     .Lmerge_vec
.Lmerge_scalar:
    cmp     %rdx, %rax
    jae     .Lmerge_done
.Lmerge_s1:
    mov     (%r13,%rax,8), %rbx
    add     (%r14,%rax,8), %rbx
    add     (%r15,%rax,8), %rbx
    add     %rbx, (%rcx,%rax,8)
    inc     %rax
    cmp     %rdx, %rax
    jb      .Lmerge_s1
.Lmerge_done:
    vzeroupper
    jmp     .Lepilogue

/* ------------------------------------------------------------------ */
/* simple path                                                         */
/* ------------------------------------------------------------------ */
    .p2align 4
.Lsimple:
    mov     %r8, %rbx
    shr     $2, %rbx
    jz      .Ls_tail_pre
    .p2align 4
.Ls_loop:
    mov     (%r9), %rax
    mov     8(%r9), %rsi
    mov     16(%r9), %r10
    mov     24(%r9), %r11
    addq    $1, (%rcx,%rax,8)
    addq    $1, (%rcx,%rsi,8)
    addq    $1, (%rcx,%r10,8)
    addq    $1, (%rcx,%r11,8)
    add     $32, %r9
    dec     %rbx
    jnz     .Ls_loop
.Ls_tail_pre:
    mov     %r8, %rdi
    and     $3, %rdi
    jz      .Lepilogue
.Ls_tail:
    mov     (%r9), %rax
    addq    $1, (%rcx,%rax,8)
    add     $8, %r9
    dec     %rdi
    jnz     .Ls_tail

/* ------------------------------------------------------------------ */
.Lepilogue:
    lea     -40(%rbp), %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
