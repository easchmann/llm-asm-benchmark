# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64 (Linux) calling convention:
#   %rdi = n        -> number of elements in data       (>= 1)
#   %rsi = data     -> input values, each in [0, nbins-1]
#   %rdx = nbins    -> number of bins in hist           (>= 1)
#   %rcx = hist     -> output bins, initial contents undefined
#
# Semantics:
#   for (b = 0; b < nbins; b++) hist[b] = 0;
#   for (i = 0; i < n; i++)     hist[data[i]]++;
#
# Only %rax, %rcx, %rdx, %rsi, %rdi, %r8-%r11 are used (all caller-saved).

    .text
    .p2align 4

    .globl  histogram
    .type   histogram, @function
histogram:
    /* Save n for the counting pass.  %rsi (data) and %rcx (hist)
       are not touched by the zeroing phase, so they stay valid.   */
    movq    %rdi, %r10

    /* ---------------------- zero hist[0 .. nbins-1] ---------------------- */
    vpxor   %ymm0, %ymm0, %ymm0        /* %ymm0 = 0 (and %xmm0 = 0) */
    movq    %rdx, %rax
    shrq    $2, %rax                   /* number of 32-byte chunks (4 longs) */
    movq    %rcx, %r9                  /* running output pointer */
    testq   %rax, %rax
    jz      .Lzero_rem
.Lzero_vec:
    vmovdqu %ymm0, (%r9)
    addq    $32, %r9
    decq    %rax
    jnz     .Lzero_vec
.Lzero_rem:
    andq    $3, %rdx                   /* nbins % 4 leftover longs (0..3) */
    jz      .Lcount
.Lzero_scalar:
    movq    $0, (%r9)
    addq    $8, %r9
    decq    %rdx
    jnz     .Lzero_scalar

    /* -------------------- hist[data[i]]++ for i in [0,n) -------------------- */
.Lcount:
    xorl    %eax, %eax                 /* i = 0 (upper bits cleared too) */
    movq    %r10, %r11
    andq    $-4, %r11                  /* n4 = n - (n % 4) */
    jz      .Ltail                     /* n < 4: only the scalar loop runs */
.Lloop4:
    movq    (%rsi,%rax,8),   %r8
    movq    8(%rsi,%rax,8),  %r9
    movq    16(%rsi,%rax,8), %rdi
    movq    24(%rsi,%rax,8), %rdx
    incq    (%rcx,%r8,8)
    incq    (%rcx,%r9,8)
    incq    (%rcx,%rdi,8)
    incq    (%rcx,%rdx,8)
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Lloop4
.Ltail:
    cmpq    %r10, %rax
    jae     .Ldone
.Ltail_loop:
    movq    (%rsi,%rax,8), %r8
    incq    (%rcx,%r8,8)
    incq    %rax
    cmpq    %r10, %rax
    jb      .Ltail_loop
.Ldone:
    vzeroupper
    ret

    .size   histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
