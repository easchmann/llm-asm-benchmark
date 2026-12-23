/* void histogram(long n, const long *data, long nbins, long *hist)
 *
 *   %rdi = n, %rsi = data, %rdx = nbins, %rcx = hist   (System V AMD64)
 *
 * hist[b] = number of i in [0,n) with data[i] == b.
 *
 * Uses only scratch registers (%rax, %r8, %r9, %r10, %ymm0);
 * no stack use, no calls, no callee-saved registers touched.
 */
    .text
    .p2align 4
    .globl  histogram
    .type   histogram, @function
histogram:
    /* ---------- zero hist[0 .. nbins-1] ---------- */
    vpxor   %xmm0, %xmm0, %xmm0       /* ymm0 = 0 (zeroes full register) */
    xor     %eax, %eax                /* element index */
    mov     %rdx, %r8
    shr     $2, %r8                   /* number of full 4-element blocks */
    test    %r8, %r8
    jz      .Lzero_tail_check
    .p2align 4
.Lzero_vec:
    vmovdqu %ymm0, (%rcx,%rax,8)      /* hist[i..i+3] = 0 */
    add     $4, %rax
    dec     %r8
    jnz     .Lzero_vec
.Lzero_tail_check:
    cmp     %rdx, %rax
    jae     .Lzero_done
    .p2align 4
.Lzero_scalar:                        /* remaining nbins & 3 elements */
    movq    $0, (%rcx,%rax,8)
    inc     %rax
    cmp     %rdx, %rax
    jb      .Lzero_scalar
.Lzero_done:

    /* ---------- count: hist[data[i]]++ ---------- */
    xor     %eax, %eax                /* element index */
    mov     %rdi, %r9
    shr     $1, %r9                   /* number of full pairs */
    test    %r9, %r9
    jz      .Lcount_tail
    .p2align 4
.Lcount_pairs:
    mov     (%rsi,%rax,8), %r8        /* data[i]   */
    mov     8(%rsi,%rax,8), %r10      /* data[i+1] */
    incq    (%rcx,%r8,8)              /* hist[data[i]]++   */
    incq    (%rcx,%r10,8)             /* hist[data[i+1]]++ */
    add     $2, %rax
    dec     %r9
    jnz     .Lcount_pairs
.Lcount_tail:
    test    $1, %rdi                  /* handle odd n */
    jz      .Ldone
    mov     (%rsi,%rax,8), %r8
    incq    (%rcx,%r8,8)
.Ldone:
    vzeroupper
    ret
    .size   histogram, .-histogram
