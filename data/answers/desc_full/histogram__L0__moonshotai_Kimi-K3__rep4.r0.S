/* histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 calling convention:
 *   rdi = n
 *   rsi = data
 *   rdx = nbins
 *   rcx = hist
 *
 * Clobbers: rax, rcx, rdx, rsi, rdi, r8, r9, ymm0
 * (only caller-saved registers are used)
 */

    .text
    .globl  histogram
    .type   histogram, @function
histogram:
    /* ------------------------------------------------------------------
     * Phase 1: zero hist[0 .. nbins-1]
     * ------------------------------------------------------------------ */
    vpxor   %ymm0, %ymm0, %ymm0       /* ymm0 = four zero longs          */
    xor     %r8, %r8                  /* r8 = element index              */
    mov     %rdx, %r9
    shr     $2, %r9                   /* r9 = nbins / 4 (full vectors)   */
    je      .Lzero_tail_check

.Lzero_vec_loop:
    vmovdqu %ymm0, (%rcx,%r8,8)       /* hist[i..i+3] = 0                */
    add     $4, %r8
    dec     %r9
    jne     .Lzero_vec_loop

.Lzero_tail_check:
    and     $3, %rdx                  /* rdx = nbins % 4 (remaining)     */
    je      .Lzero_done

.Lzero_tail_loop:
    movq    $0, (%rcx,%r8,8)
    add     $1, %r8
    dec     %rdx
    jne     .Lzero_tail_loop

.Lzero_done:
    /* ------------------------------------------------------------------
     * Phase 2: for each i, hist[data[i]]++
     * ------------------------------------------------------------------ */
    xor     %r8, %r8                  /* r8 = i                          */
    mov     %rdi, %r9
    shr     $2, %r9                   /* r9 = n / 4 (unrolled groups)    */
    je      .Lcount_tail_check

    .p2align 4
.Lcount_vec_loop:
    mov     (%rsi,%r8,8), %rax
    incq    (%rcx,%rax,8)
    mov     8(%rsi,%r8,8), %rax
    incq    (%rcx,%rax,8)
    mov     16(%rsi,%r8,8), %rax
    incq    (%rcx,%rax,8)
    mov     24(%rsi,%r8,8), %rax
    incq    (%rcx,%rax,8)
    add     $4, %r8
    dec     %r9
    jne     .Lcount_vec_loop

.Lcount_tail_check:
    and     $3, %rdi                  /* rdi = n % 4 (remaining)         */
    je      .Ldone

.Lcount_tail_loop:
    mov     (%rsi,%r8,8), %rax
    incq    (%rcx,%rax,8)
    add     $1, %r8
    dec     %rdi
    jne     .Lcount_tail_loop

.Ldone:
    vzeroupper                        /* avoid AVX/SSE transition penalty */
    ret
    .size   histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
