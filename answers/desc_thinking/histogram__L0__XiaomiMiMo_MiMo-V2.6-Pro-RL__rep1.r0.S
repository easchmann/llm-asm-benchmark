/*  void histogram(long n, const long *data, long nbins, long *hist);
 *
 *  System V AMD64 ABI:
 *      rdi = n      rsi = data      rdx = nbins      rcx = hist
 *
 *  Only caller-saved registers are used and the function calls nothing,
 *  so no stack frame / callee-saved register handling is required.
 *
 *  SIMD usage (SSE2/AVX2 level): 256-bit stores for clearing hist.
 *  The accumulation itself must be scalar (no scatter before AVX-512).
 */

        .text
        .globl  histogram
        .type   histogram, @function
histogram:

        /* ---------- pass 1: hist[b] = 0 for 0 <= b < nbins ---------- */

        movq    %rcx, %r8               /* r8  = hist base (kept for pass 2)   */
        movq    %rdx, %r9               /* r9  = nbins                         */
        andq    $3, %rdx                /* rdx = nbins & 3     (qword tail)    */
        shrq    $2, %r9                 /* r9  = nbins >> 2    (32-byte chunks)*/

        vpxor   %ymm0, %ymm0, %ymm0     /* ymm0 = 0                            */
        movq    %r8, %rax               /* rax = write cursor                  */

        .p2align 4
.Lzero_pair:                            /* two 32-byte chunks per iteration    */
        cmpq    $2, %r9
        jb      .Lzero_block
        vmovdqu %ymm0, (%rax)
        vmovdqu %ymm0, 32(%rax)
        addq    $64, %rax
        subq    $2, %r9
        jmp     .Lzero_pair

.Lzero_block:                           /* at most one leftover 32-byte chunk  */
        testq   %r9, %r9
        jz      .Lzero_tail
        vmovdqu %ymm0, (%rax)
        addq    $32, %rax

.Lzero_tail:                            /* 0..3 remaining qwords               */
        testq   %rdx, %rdx
        jz      .Lzero_done
.Lzero_qword:
        movq    $0, (%rax)
        addq    $8, %rax
        decq    %rdx
        jnz     .Lzero_qword
.Lzero_done:

        /* ---------- pass 2: hist[data[i]]++ ---------- */

        movq    %rdi, %r11              /* r11 = n (elements left)             */
        cmpq    $4, %r11
        jb      .Lcount_tail

        .p2align 4
.Lcount_loop:                           /* 4 elements per iteration            */
        movq     (%rsi),   %rax         /* load all four first so the          */
        movq     8(%rsi),  %rdx         /* loads overlap the RMWs              */
        movq    16(%rsi),  %r9
        movq    24(%rsi),  %r10
        incq    (%r8,%rax,8)            /* hist[data[i+0]]++                   */
        incq    (%r8,%rdx,8)            /* hist[data[i+1]]++                   */
        incq    (%r8,%r9,8)             /* hist[data[i+2]]++                   */
        incq    (%r8,%r10,8)            /* hist[data[i+3]]++                   */
        addq    $32, %rsi
        subq    $4, %r11
        cmpq    $4, %r11
        jae     .Lcount_loop

.Lcount_tail:                           /* 0..3 remaining elements             */
        testq   %r11, %r11
        jz      .Ldone
.Lcount_qword:
        movq    (%rsi), %rax
        incq    (%r8,%rax,8)
        addq    $8, %rsi
        decq    %r11
        jnz     .Lcount_qword

.Ldone:
        vzeroupper                      /* avoid AVX->SSE transition penalty   */
        ret

        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
