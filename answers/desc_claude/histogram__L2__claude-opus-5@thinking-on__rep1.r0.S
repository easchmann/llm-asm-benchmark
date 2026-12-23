/* histogram: void histogram(long n, const long *data, long nbins, long *hist)
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Strategy:
 *   - zero the output histogram
 *   - if nbins is small, build 4 private histograms (output + 3 scratch copies
 *     on the stack) so that four independent read-modify-write chains run in
 *     parallel, then merge them.  This hides the store-to-load forwarding
 *     latency that otherwise serializes repeated bins.
 *   - otherwise fall back to a single histogram unrolled by 4.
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

/* ---------- zero hist[0 .. nbins-1] ---------- */
    pxor    %xmm0, %xmm0
    mov     %rdx, %r8               /* remaining bins */
    mov     %rcx, %r9               /* ptr            */
.Lz_head:
    cmp     $8, %r8
    jb      .Lz_tail
    movups  %xmm0,   (%r9)
    movups  %xmm0, 16(%r9)
    movups  %xmm0, 32(%r9)
    movups  %xmm0, 48(%r9)
    add     $64, %r9
    sub     $8, %r8
    jmp     .Lz_head
.Lz_tail:
    test    %r8, %r8
    jz      .Lz_done
.Lz_one:
    movq    $0, (%r9)
    add     $8, %r9
    dec     %r8
    jnz     .Lz_one
.Lz_done:

    test    %rdi, %rdi
    jle     .Ldone                  /* nothing to count */

    cmp     $1024, %rdx             /* scratch would be 3*nbins*8 bytes */
    ja      .Lsingle
    cmp     $64, %rdi               /* too few elements to bother */
    jb      .Lsingle

/* ---------- 4-way private histograms ---------- */
    mov     %rdx, %r8
    shl     $3, %r8                 /* stride = nbins*8 bytes            */
    lea     (%r8,%r8,2), %rax       /* 3 * stride                        */
    add     $63, %rax
    and     $-64, %rax              /* round up to multiple of 64        */
    sub     %rax, %rsp
    and     $-64, %rsp
    mov     %rsp, %r9               /* h1 */

    /* zero the scratch area (rax bytes, multiple of 64, rax >= 64) */
    mov     %rsp, %r10
    mov     %rax, %r11
.Lz2:
    movups  %xmm0,   (%r10)
    movups  %xmm0, 16(%r10)
    movups  %xmm0, 32(%r10)
    movups  %xmm0, 48(%r10)
    add     $64, %r10
    sub     $64, %r11
    jnz     .Lz2

    lea     (%r9,%r8,1), %r12       /* h2 */
    lea     (%r9,%r8,2), %r13       /* h3 */

    mov     %rdi, %r11
    and     $-4, %r11               /* count rounded down to multiple of 4 */
    lea     (%rsi,%r11,8), %r10     /* end of the unrolled region          */
    sub     %r11, %rdi              /* leftover element count              */
    cmp     %rsi, %r10
    je      .Ltail4

    .p2align 4
.Lloop4:
    mov       (%rsi), %rax
    mov      8(%rsi), %rbx
    mov     16(%rsi), %r11
    mov     24(%rsi), %r8
    incq    (%rcx,%rax,8)
    incq    (%r9,%rbx,8)
    incq    (%r12,%r11,8)
    incq    (%r13,%r8,8)
    add     $32, %rsi
    cmp     %rsi, %r10
    jne     .Lloop4

.Ltail4:
    test    %rdi, %rdi
    jz      .Lmerge
.Lt4:
    mov     (%rsi), %rax
    incq    (%rcx,%rax,8)
    add     $8, %rsi
    dec     %rdi
    jnz     .Lt4

/* ---------- merge the four partial histograms ---------- */
.Lmerge:
    xor     %rax, %rax              /* bin index */
    mov     %rdx, %r11
    shr     $1, %r11                /* number of 2-bin pairs */
    jz      .Lm_tail
    .p2align 4
.Lm2:
    movdqu  (%rcx,%rax,8), %xmm0
    movdqu  (%r9,%rax,8),  %xmm1
    movdqu  (%r12,%rax,8), %xmm2
    movdqu  (%r13,%rax,8), %xmm3
    paddq   %xmm1, %xmm0
    paddq   %xmm3, %xmm2
    paddq   %xmm2, %xmm0
    movdqu  %xmm0, (%rcx,%rax,8)
    add     $2, %rax
    dec     %r11
    jnz     .Lm2
.Lm_tail:
    cmp     %rdx, %rax
    jae     .Ldone
    mov     (%r9,%rax,8),  %r8
    add     (%r12,%rax,8), %r8
    add     (%r13,%rax,8), %r8
    add     %r8, (%rcx,%rax,8)
    jmp     .Ldone

/* ---------- single histogram path (large nbins / tiny n) ---------- */
    .p2align 4
.Lsingle:
    mov     %rdi, %r11
    and     $-4, %r11
    lea     (%rsi,%r11,8), %r10
    sub     %r11, %rdi
    cmp     %rsi, %r10
    je      .Ls_tail
    .p2align 4
.Ls4:
    mov       (%rsi), %rax
    mov      8(%rsi), %rbx
    mov     16(%rsi), %r11
    mov     24(%rsi), %r8
    incq    (%rcx,%rax,8)
    incq    (%rcx,%rbx,8)
    incq    (%rcx,%r11,8)
    incq    (%rcx,%r8,8)
    add     $32, %rsi
    cmp     %rsi, %r10
    jne     .Ls4
.Ls_tail:
    test    %rdi, %rdi
    jz      .Ldone
.Ls1:
    mov     (%rsi), %rax
    incq    (%rcx,%rax,8)
    add     $8, %rsi
    dec     %rdi
    jnz     .Ls1

.Ldone:
    lea     -24(%rbp), %rsp
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
