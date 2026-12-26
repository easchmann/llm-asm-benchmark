/*
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * hist[] is zero-initialized (its initial contents are undefined), then
 * every element v of data[] performs one `incq (hist + v*8)`.
 *
 * Fast paths use AVX for the zero-fill; the counting loop is a software
 * unrolled scalar loop, which stays correct for arbitrary duplicate
 * values (gather/scatter tricks lose increments when a block contains
 * repeated values, so they are deliberately avoided here).
 *
 * System V x86-64 ABI, GNU/AT&T syntax, leaf function: no stack use,
 * only volatile registers touched, no external calls.
 */
        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4
histogram:
        /* rdi = n, rsi = data, rdx = nbins, rcx = hist */

        movq    %rcx, %r8               /* r8 = hist base (must survive)   */

        /* ---------- zero hist[0 .. nbins-1] : nbins*8 bytes ---------- */
        movq    %rdx, %r9
        shlq    $3, %r9                 /* r9 = total bytes to clear       */
        movq    %r9, %rcx
        shrq    $5, %rcx                /* number of full 32-byte blocks   */
        movq    %r8, %r11               /* r11 = running store pointer     */
        vpxor   %ymm0, %ymm0, %ymm0     /* zero vector in ymm0             */
        testq   %rcx, %rcx
        jz      .Lztail
.Lzblocks:
        vmovdqu %ymm0, (%r11)
        addq    $32, %r11
        decq    %rcx
        jne     .Lzblocks
.Lztail:
        /* leftover bytes are a multiple of 8 in {0, 8, 16, 24}           */
        testq   $16, %r9
        jz      .Lztail8
        vmovdqu %xmm0, (%r11)
        addq    $16, %r11
.Lztail8:
        testq   $8, %r9
        jz      .Lzdone
        xorl    %eax, %eax
        movq    %rax, (%r11)            /* final 8-byte slot               */
.Lzdone:

        /* ---------- main counting loop ---------- */
        movq    %rdi, %rcx
        andq    $7, %rcx                /* rcx = n % 8 (trailing elements) */
        shrq    $3, %rdi                /* rdi = number of 8-element blocks*/
        testq   %rdi, %rdi
        jz      .Ltail
        .p2align 4
.Lmain8:
        movq    (%rsi),      %rax
        incq    (%r8,%rax,8)
        movq    8(%rsi),     %r9
        incq    (%r8,%r9,8)
        movq    16(%rsi),    %r10
        incq    (%r8,%r10,8)
        movq    24(%rsi),    %rdx
        incq    (%r8,%rdx,8)
        movq    32(%rsi),    %rax
        incq    (%r8,%rax,8)
        movq    40(%rsi),    %r9
        incq    (%r8,%r9,8)
        movq    48(%rsi),    %r10
        incq    (%r8,%r10,8)
        movq    56(%rsi),    %rdx
        incq    (%r8,%rdx,8)
        addq    $64, %rsi
        decq    %rdi
        jne     .Lmain8
.Ltail:
        /* 0..7 trailing elements (rsi already points at them)            */
        testq   %rcx, %rcx
        jz      .Ldone
        .p2align 4
.Ltail_loop:
        movq    (%rsi), %rax
        incq    (%r8,%rax,8)
        addq    $8, %rsi
        decq    %rcx
        jne     .Ltail_loop
.Ldone:
        vzeroupper
        ret

        .size histogram, .-histogram
        .section .note.GNU-stack,"",@progbits
