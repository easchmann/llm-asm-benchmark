.globl histogram
.text
histogram:
    /* rdi = n, rsi = data, rdx = nbins, rcx = hist */

    /* Zero hist array */
    xorl    %eax, %eax
    movq    %rcx, %r8        /* r8 = hist pointer for zeroing */
    movq    %rdx, %r9        /* r9 = nbins counter */
    testq   %r9, %r9
    jz      .Lzero_done

.Lzero_loop:
    movq    $0, (%r8)
    addq    $8, %r8
    decq    %r9
    jnz     .Lzero_loop

.Lzero_done:
    testq   %rdi, %rdi
    jz      .Ldone

    xorq    %r10, %r10        /* i = 0 */

.Lloop:
    movq    (%rsi, %r10, 8), %r11   /* r11 = data[i] */
    incq    (%rcx, %r11, 8)         /* hist[data[i]]++ */
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lloop

.Ldone:
    ret
