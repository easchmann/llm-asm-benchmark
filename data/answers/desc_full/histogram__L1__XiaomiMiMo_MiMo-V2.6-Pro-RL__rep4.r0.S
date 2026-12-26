/* histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 ABI:
 *      rdi = n            (long)
 *      rsi = data         (const long *)
 *      rdx = nbins        (long)
 *      rcx = hist         (long *)
 *
 * Algorithm:
 *   1) zero hist[0 .. nbins-1] with 256-bit stores (AVX) + scalar tail
 *   2) count: 8 elements per iteration, all loads are issued first, then
 *      8 independent memory RMW increments  hist[data[i]] += 1
 *   3) scalar tail for the last 0..7 elements
 *
 * Register allocation:
 *      rdi = hist base (fixed)
 *      rsi = data pointer (walks forward)
 *      r10 = data + (n & ~7)*8   (end of the 8-wide chunks)
 *      r12 = data + n*8          (end of the array)
 *      rax,rbx,rcx,rdx,r8,r9,r11,r13 = data values / scratch
 *      rbx, r12, r13 are callee-saved and are preserved.
 */

        .text
        .globl  histogram
        .type   histogram, @function
histogram:
        pushq   %rbx
        pushq   %r12
        pushq   %r13

        movq    %rdi, %rax              /* rax = n                        */
        movq    %rcx, %rdi              /* rdi = hist (base, fixed)       */
        leaq    (%rsi,%rax,8), %r12     /* r12 = data + n*8  (end)        */
        andq    $-8, %rax               /* round n down to a multiple of 8*/
        leaq    (%rsi,%rax,8), %r10     /* r10 = end of 8-wide chunks     */

/* ------------------------------------------------------------------ *
 * 1) zero hist[0 .. nbins-1]                                          *
 * ------------------------------------------------------------------ */
        vpxor   %ymm0, %ymm0, %ymm0
        movq    %rdi, %r11              /* r11 = write cursor             */
        movq    %rdx, %rax              /* rax = nbins                    */
        shrq    $4, %rax                /* nbins / 16  (128-byte blocks)  */
        testq   %rax, %rax
        jz      .Lzero4
.Lzero16:
        vmovdqu %ymm0,   (%r11)
        vmovdqu %ymm0, 32(%r11)
        vmovdqu %ymm0, 64(%r11)
        vmovdqu %ymm0, 96(%r11)
        addq    $128, %r11
        decq    %rax
        jnz     .Lzero16

.Lzero4:
        movq    %rdx, %rax
        andq    $15, %rax               /* leftover = nbins & 15          */
        shrq    $2, %rax                /* 32-byte blocks in leftover     */
        testq   %rax, %rax
        jz      .Lzero1
.Lzero4loop:
        vmovdqu %ymm0, (%r11)
        addq    $32, %r11
        decq    %rax
        jnz     .Lzero4loop

.Lzero1:
        movq    %rdx, %rax
        andq    $3, %rax                /* scalar tail = nbins & 3        */
        testq   %rax, %rax
        jz      .Lzero_done
.Lzero1loop:
        movq    $0, (%r11)
        addq    $8, %r11
        decq    %rax
        jnz     .Lzero1loop
.Lzero_done:

/* ------------------------------------------------------------------ *
 * 2) counting loop : 8 increments per iteration                       *
 * ------------------------------------------------------------------ */
        cmpq    %r10, %rsi
        jae     .Ltail
        .p2align 4
.Lloop8:
        movq      (%rsi), %rax
        movq     8(%rsi), %rbx
        movq    16(%rsi), %rcx
        movq    24(%rsi), %rdx
        movq    32(%rsi), %r8
        movq    40(%rsi), %r9
        movq    48(%rsi), %r11
        movq    56(%rsi), %r13

        addq    $1,   (%rdi,%rax,8)
        addq    $1,   (%rdi,%rbx,8)
        addq    $1,   (%rdi,%rcx,8)
        addq    $1,   (%rdi,%rdx,8)
        addq    $1,   (%rdi,%r8,8)
        addq    $1,   (%rdi,%r9,8)
        addq    $1,   (%rdi,%r11,8)
        addq    $1,   (%rdi,%r13,8)

        addq    $64, %rsi
        cmpq    %r10, %rsi
        jb      .Lloop8

/* ------------------------------------------------------------------ *
 * 3) tail : remaining 0..7 elements                                   *
 * ------------------------------------------------------------------ */
.Ltail:
        cmpq    %r12, %rsi
        jae     .Ldone
.Lloop1:
        movq      (%rsi), %rax
        addq    $1,   (%rdi,%rax,8)
        addq    $8, %rsi
        cmpq    %r12, %rsi
        jb      .Lloop1

.Ldone:
        vzeroupper                      /* leave clean upper YMM state    */
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
