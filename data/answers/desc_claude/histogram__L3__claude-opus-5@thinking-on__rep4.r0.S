/* histogram: void histogram(long n, const long *data, long nbins, long *hist)
 *
 * rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Strategy:
 *   - hist is output only, so it is first zeroed.
 *   - For small nbins (<= 512) four private sub-histograms are used (one in
 *     the caller's hist, three on the stack).  This breaks the
 *     store-to-load-forwarding dependency chain that otherwise serializes
 *     "incq (base,idx,8)" when consecutive elements hit the same bin.
 *     The four tables (<= 16 KiB) stay in L1.  They are summed at the end.
 *   - For large nbins a single table is updated with a 4x unrolled loop.
 *
 * Only SSE2 is used (always available on x86-64), no calls are made.
 */

    .text

/* zero \cnt 64-bit words starting at \ptr; clobbers \ptr, \cnt, xmm0 */
.macro ZEROMEM ptr, cnt
    pxor    %xmm0, %xmm0
1:
    cmp     $8, \cnt
    jb      2f
    movups  %xmm0, (\ptr)
    movups  %xmm0, 16(\ptr)
    movups  %xmm0, 32(\ptr)
    movups  %xmm0, 48(\ptr)
    add     $64, \ptr
    sub     $8, \cnt
    jmp     1b
2:
    test    \cnt, \cnt
    jz      4f
3:
    movq    $0, (\ptr)
    add     $8, \ptr
    dec     \cnt
    jnz     3b
4:
.endm

    .globl  histogram
    .type   histogram, @function
    .align  16
histogram:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12              /* n     */
    mov     %rsi, %r13              /* data  */
    mov     %rdx, %r14              /* nbins */
    mov     %rcx, %r15              /* hist  */

    cmp     $512, %r14
    ja      .Lsimple

/* ------------------------------------------------------------------ */
/* 4-way private histograms                                           */
/* ------------------------------------------------------------------ */
    mov     %r14, %rax
    shl     $3, %rax                /* bytes per table */
    lea     (%rax,%rax,2), %rbx     /* 3 * bytes       */
    sub     %rbx, %rsp
    and     $-16, %rsp
    mov     %rsp, %rbx              /* h1 base */

    /* zero caller's hist */
    mov     %r15, %rdi
    mov     %r14, %rsi
    ZEROMEM %rdi, %rsi

    /* zero the three scratch tables (3 * nbins words) */
    mov     %rbx, %rdi
    lea     (%r14,%r14,2), %rsi
    ZEROMEM %rdi, %rsi

    /* set up the four table bases */
    mov     %r15, %rcx              /* h0 */
    mov     %r14, %rax
    shl     $3, %rax                /* table size in bytes */
    lea     (%rbx,%rax), %r9        /* h2 */
    lea     (%r9,%rax), %r11        /* h3 */

    mov     %r13, %rsi              /* cursor */
    mov     %r12, %rdi
    and     $-4, %rdi
    lea     (%rsi,%rdi,8), %rdi     /* end of 4-unrolled region */
    cmp     %rsi, %rdi
    je      .Lm_tail

    .align  16
.Lm_loop:
    mov     (%rsi), %rax
    mov     8(%rsi), %rdx
    mov     16(%rsi), %r8
    mov     24(%rsi), %r10
    incq    (%rcx,%rax,8)
    incq    (%rbx,%rdx,8)
    incq    (%r9,%r8,8)
    incq    (%r11,%r10,8)
    add     $32, %rsi
    cmp     %rdi, %rsi
    jb      .Lm_loop

.Lm_tail:
    lea     (%r13,%r12,8), %rdi     /* true end of data */
    cmp     %rdi, %rsi
    jae     .Lmerge
.Lm_tail_loop:
    mov     (%rsi), %rax
    incq    (%rcx,%rax,8)
    add     $8, %rsi
    cmp     %rdi, %rsi
    jb      .Lm_tail_loop

/* hist[i] += h1[i] + h2[i] + h3[i] */
.Lmerge:
    xor     %rax, %rax              /* byte offset */
    mov     %r14, %rdx
    shr     $1, %rdx                /* number of 2-word pairs */
    test    %rdx, %rdx
    jz      .Lmerge_tail

    .align  16
.Lmerge_loop:
    movdqu  (%rcx,%rax), %xmm0
    movdqu  (%rbx,%rax), %xmm1
    movdqu  (%r9,%rax), %xmm2
    movdqu  (%r11,%rax), %xmm3
    paddq   %xmm1, %xmm0
    paddq   %xmm3, %xmm2
    paddq   %xmm2, %xmm0
    movdqu  %xmm0, (%rcx,%rax)
    add     $16, %rax
    dec     %rdx
    jnz     .Lmerge_loop

.Lmerge_tail:
    test    $1, %r14b
    jz      .Ldone
    mov     (%rbx,%rax), %rdx
    add     (%r9,%rax), %rdx
    add     (%r11,%rax), %rdx
    add     %rdx, (%rcx,%rax)
    jmp     .Ldone

/* ------------------------------------------------------------------ */
/* single table (large nbins)                                         */
/* ------------------------------------------------------------------ */
    .align  16
.Lsimple:
    mov     %r15, %rdi
    mov     %r14, %rsi
    ZEROMEM %rdi, %rsi

    mov     %r15, %rcx              /* hist base */
    mov     %r13, %rsi              /* cursor    */
    mov     %r12, %rdi
    and     $-4, %rdi
    lea     (%rsi,%rdi,8), %rdi
    cmp     %rsi, %rdi
    je      .Ls_tail

    .align  16
.Ls_loop:
    mov     (%rsi), %rax
    mov     8(%rsi), %rdx
    mov     16(%rsi), %r8
    mov     24(%rsi), %r10
    incq    (%rcx,%rax,8)
    incq    (%rcx,%rdx,8)
    incq    (%rcx,%r8,8)
    incq    (%rcx,%r10,8)
    add     $32, %rsi
    cmp     %rdi, %rsi
    jb      .Ls_loop

.Ls_tail:
    lea     (%r13,%r12,8), %rdi
    cmp     %rdi, %rsi
    jae     .Ldone
.Ls_tail_loop:
    mov     (%rsi), %rax
    incq    (%rcx,%rax,8)
    add     $8, %rsi
    cmp     %rdi, %rsi
    jb      .Ls_tail_loop

.Ldone:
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
