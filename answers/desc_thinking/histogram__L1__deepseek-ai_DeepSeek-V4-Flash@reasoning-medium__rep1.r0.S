/* histogram function */
.globl histogram
histogram:
    /* Parameters:
       rdi = n
       rsi = data
       rdx = nbins
       rcx = hist */

    /* Zero out hist using 256-bit stores (AVX2) */
    movq  %rdx, %r8          /* r8 = nbins */
    vpxor %ymm0, %ymm0, %ymm0
    xorl  %eax, %eax         /* i = 0 */

.Lzero_loop:
    leaq  4(%rax), %r9       /* r9 = i+4 */
    cmpq  %r8, %r9
    jg    .Lzero_tail
    vmovdqu %ymm0, (%rcx,%rax,8)
    movq  %r9, %rax
    jmp   .Lzero_loop

.Lzero_tail:
    leaq  2(%rax), %r9
    cmpq  %r8, %r9
    jg    .Lzero_one
    vmovdqu %xmm0, (%rcx,%rax,8)   /* zero 2 longs */
    movq  %r9, %rax

.Lzero_one:
    cmpq  %r8, %rax
    jge   .Lzero_done
    movq  $0, (%rcx,%rax,8)
    incq  %rax
    jmp   .Lzero_one

.Lzero_done:

    /* Count frequencies using a scalar, unrolled loop */
    movq  %rdi, %r10         /* r10 = n */
    xorl  %eax, %eax         /* i = 0 */

.Lcount_loop:
    leaq  4(%rax), %r11      /* r11 = i+4 */
    cmpq  %r10, %r11
    jg    .Lcount_tail

    movq  (%rsi,%rax,8), %r9
    incq  (%rcx,%r9,8)
    movq  8(%rsi,%rax,8), %r9
    incq  (%rcx,%r9,8)
    movq  16(%rsi,%rax,8), %r9
    incq  (%rcx,%r9,8)
    movq  24(%rsi,%rax,8), %r9
    incq  (%rcx,%r9,8)

    addq  $4, %rax
    jmp   .Lcount_loop

.Lcount_tail:
    cmpq  %r10, %rax
    jge   .Ldone
    movq  (%rsi,%rax,8), %r9
    incq  (%rcx,%r9,8)
    incq  %rax
    jmp   .Lcount_tail

.Ldone:
    vzeroupper               /* avoid AVX/SSE transition penalty */
    ret
