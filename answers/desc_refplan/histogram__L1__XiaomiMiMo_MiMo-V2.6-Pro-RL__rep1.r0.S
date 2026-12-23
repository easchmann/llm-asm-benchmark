/* void histogram(long n, const long *data, long nbins, long *hist)
 * x86-64, System V AMD64 ABI, AT&T syntax, GNU assembler.
 *
 * rdi = n     rsi = data     rdx = nbins     rcx = hist
 * data[i] is always in [0, nbins-1], so no bounds checks are needed.
 */

        .text
        .globl  histogram
        .type   histogram, @function

        .p2align 4
histogram:

        /* ---------- 1. hist[] = 0 (hist is undefined on entry) ---------- */

        xorq    %rax, %rax              /* b = 0 */
        cmpq    $4, %rdx
        jb      .Lzero_scalar           /* nbins < 4 -> scalar only */

        movq    %rdx, %r8
        andq    $-4, %r8                /* bnd = nbins & ~3  (vector part length) */
        vpxor   %xmm0, %xmm0, %xmm0     /* ymm0 = 0 (VEX form zeroes the upper half) */

        .p2align 4
.Lzero_vec:
        vmovdqu %ymm0, (%rcx,%rax,8)    /* hist[b..b+3] = 0 */
        addq    $4, %rax
        cmpq    %r8, %rax
        jb      .Lzero_vec
        vzeroupper                      /* avoid AVX/SSE transition penalty later */
        cmpq    %rdx, %rax
        jae     .Lzero_done             /* nothing left over */

.Lzero_scalar:                          /* b in rax, end in rdx */
        movq    $0, (%rcx,%rax,8)
        incq    %rax
        cmpq    %rdx, %rax
        jb      .Lzero_scalar

.Lzero_done:

        /* ---------- 2. count: hist[data[i]]++ ---------- */

        xorq    %rax, %rax              /* i = 0 */
        movq    %rdi, %rdx
        andq    $-4, %rdx               /* iend4 = n & ~3 */
        testq   %rdx, %rdx
        jz      .Lcount_tail            /* n < 4 -> scalar only */

        .p2align 4
.Lcount_unroll:
        prefetcht0  1024(%rsi,%rax,8)   /* pull ahead data[i+16..] */
        movq        (%rsi,%rax,8), %r8
        movq       8(%rsi,%rax,8), %r9
        movq      16(%rsi,%rax,8), %r10
        movq      24(%rsi,%rax,8), %r11
        incq    (%rcx,%r8,8)            /* hist[data[i  ]]++ */
        incq    (%rcx,%r9,8)            /* hist[data[i+1]]++ */
        incq    (%rcx,%r10,8)           /* hist[data[i+2]]++ */
        incq    (%rcx,%r11,8)           /* hist[data[i+3]]++ */
        addq    $4, %rax
        cmpq    %rdx, %rax
        jb      .Lcount_unroll

.Lcount_tail:                           /* i in rax, n in rdi */
        cmpq    %rdi, %rax
        jae     .Ldone

        .p2align 4
.Lcount_one:
        movq    (%rsi,%rax,8), %r8
        incq    (%rcx,%r8,8)
        incq    %rax
        cmpq    %rdi, %rax
        jb      .Lcount_one

.Ldone:
        ret

        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
