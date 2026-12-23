/*
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 *      hist[b] = |{ i in [0,n) : data[i] == b }|      for 0 <= b < nbins
 *
 * System V AMD64 ABI arguments:
 *      %rdi = n      (>= 1)
 *      %rsi = data   (n 64-bit values, each one in [0, nbins-1])
 *      %rdx = nbins  (>= 1)
 *      %rcx = hist   (nbins 64-bit slots, output only, disjoint from data)
 *
 * Plan:
 *      1) clear hist[0 .. nbins-1] with 256-bit stores (unaligned-safe,
 *         but aligned whenever the pointer allows it);
 *      2) walk over data, 8 values per iteration, incrementing hist[data[i]].
 *
 * No calls.  Only %rax, %rdx, %r8-%r11 are used as scratch; no callee-saved
 * register is touched and no stack space is used.
 * Vector operations (AVX1/2) are used only for the clearing of "hist".
 */

        .text
        .p2align 4
        .globl  histogram
        .type   histogram, @function
histogram:

        /* ----- nbins == 1 : every value sits in bin 0 -> hist[0] = n ----- */
        cmpq    $1, %rdx
        jne     .Lzero_begin
        movq    %rdi, (%rcx)
        ret

        /* ================= clear hist[0 .. nbins-1] ===================== */
.Lzero_begin:
        vxorps  %ymm0, %ymm0, %ymm0             /* 32 bytes of zeroes */

        /* k = number of leading longs to clear before the pointer becomes
           32 byte aligned  (k = 0,1,2,3)                                */
        movq    %rcx, %rax
        shrq    $3, %rax
        negq    %rax
        andq    $3, %rax                        /* %rax = k */
        cmpq    %rdx, %rax
        ja      .Lzero_scalar_all               /* nbins too small for the
                                                   alignment prologue */

        /* --- clear the first k entries with ordinary stores --- */
        testq   %rax, %rax
        jz      .Lzero_aligned
        movq    $0, (%rcx)
        cmpq    $1, %rax
        je      .Lzero_aligned
        movq    $0, 8(%rcx)
        cmpq    $2, %rax
        je      .Lzero_aligned
        movq    $0, 16(%rcx)

.Lzero_aligned:
        leaq    (%rcx,%rax,8), %r8              /* 32-byte-aligned write ptr */
        subq    %rax, %rdx                      /* remaining entries */
        movq    %rdx, %rax
        shrq    $2, %rax                        /* 4 longs per ymm store */
        testq   %rax, %rax
        jz      .Lzero_tail

        .p2align 4
.Lzero_loop:
        vmovdqu %ymm0,   (%r8)                  /*  0.. 3 */
        vmovdqu %ymm0, 32(%r8)                  /*  4.. 7 */
        vmovdqu %ymm0, 64(%r8)                  /*  8..11 */
        vmovdqu %ymm0, 96(%r8)                  /* 12..15 */
        addq    $128, %r8
        decq    %rax
        jnz     .Lzero_loop

        /* 0..3 entries left */
.Lzero_tail:
        andq    $3, %rdx
        jz      .Lcount_begin
        cmpq    $2, %rdx
        jb      .Lzero_tail1
        vmovdqu %xmm0, (%r8)                    /* 2 entries */
        je      .Lcount_begin                   /* flags still from cmpq */
        movq    $0, 16(%r8)                     /* 3rd entry */
        jmp     .Lcount_begin
.Lzero_tail1:
        movq    $0, (%r8)
        jmp     .Lcount_begin

        /* nbins < k : just clear it entry by entry (nbins is 1 or 2 here) */
.Lzero_scalar_all:
        movq    $0, (%rcx)
        decq    %rdx
        jz      .Lcount_begin
        movq    $0, 8(%rcx)
        decq    %rdx
        jz      .Lcount_begin
        movq    $0, 16(%rcx)

        /* ======================= count the data ======================== */
.Lcount_begin:
        cmpq    $8, %rdi
        jl      .Ltail

        .p2align 4
.Lcount_loop:                                   /* 8 values per iteration */
        movq      (%rsi), %r8
        movq    8(%rsi), %r9
        movq   16(%rsi), %r10
        movq   24(%rsi), %r11
        incq    (%rcx,%r8,8)
        incq    (%rcx,%r9,8)
        incq    (%rcx,%r10,8)
        incq    (%rcx,%r11,8)

        movq   32(%rsi), %r8
        movq   40(%rsi), %r9
        movq   48(%rsi), %r10
        movq   56(%rsi), %r11
        addq    $64, %rsi
        incq    (%rcx,%r8,8)
        incq    (%rcx,%r9,8)
        incq    (%rcx,%r10,8)
        incq    (%rcx,%r11,8)

        subq    $8, %rdi
        cmpq    $8, %rdi
        jge     .Lcount_loop

        /* ------------------- 0..7 leftovers ------------------- */
.Ltail:
        cmpq    $4, %rdi
        jl      .Ltail2
        movq      (%rsi), %r8
        movq    8(%rsi), %r9
        movq   16(%rsi), %r10
        movq   24(%rsi), %r11
        addq    $32, %rsi
        incq    (%rcx,%r8,8)
        incq    (%rcx,%r9,8)
        incq    (%rcx,%r10,8)
        incq    (%rcx,%r11,8)
        subq    $4, %rdi

.Ltail2:
        cmpq    $2, %rdi
        jl      .Ltail1
        movq      (%rsi), %r8
        movq    8(%rsi), %r9
        addq    $16, %rsi
        incq    (%rcx,%r8,8)
        incq    (%rcx,%r9,8)
        subq    $2, %rdi

.Ltail1:
        cmpq    $1, %rdi
        jne     .Ldone
        movq      (%rsi), %r8
        incq    (%rcx,%r8,8)

.Ldone:
        vzeroupper
        ret
        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
