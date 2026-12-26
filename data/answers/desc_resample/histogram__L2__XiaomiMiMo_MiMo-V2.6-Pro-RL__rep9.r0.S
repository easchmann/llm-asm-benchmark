/* histogram.S
 *
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * x86-64, Linux, System V AMD64 ABI, GNU assembler (AT&T syntax).
 *
 *   %rdi = n      number of elements in data
 *   %rsi = data   pointer to n 64-bit values, each in [0, nbins)
 *   %rdx = nbins  number of bins (>= 1)
 *   %rcx = hist   output array of nbins 64-bit counters (no overlap with data)
 *
 * Result:  hist[b] = number of i with data[i] == b,  0 <= b < nbins.
 *
 * Only baseline SSE2 is used (movdqu/xorpd), everything else is plain
 * integer code; no calls to other functions are made.
 */

        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4
histogram:
        /* live pointers kept in callee-saved registers:
             %rbx = data cursor, %r12 = hist base, %r13 = n            */
        pushq   %rbx
        pushq   %r12
        pushq   %r13

        movq    %rsi, %rbx              /* %rbx = data               */
        movq    %rcx, %r12              /* %r12 = hist               */
        movq    %rdi, %r13              /* %r13 = n                  */

        /* -----------------------------------------------------------------
         * Phase 1: set hist[0 .. nbins-1] = 0
         * ----------------------------------------------------------------- */
        movq    %rdx, %rcx              /* %rcx = remaining bins     */
        movq    %r12, %rdi              /* %rdi = hist cursor        */
        xorl    %eax, %eax              /* %rax = 0 (scalar tail)    */
        xorpd   %xmm0, %xmm0            /* %xmm0 = 0 (vector body)   */

        cmpq    $4, %rcx
        jb      .Lzero_tail             /* fewer than 4 bins left    */
.Lzero4:                                /* 4 bins (32 bytes) / step  */
        movdqu  %xmm0, 0(%rdi)
        movdqu  %xmm0, 16(%rdi)
        addq    $32, %rdi
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .Lzero4
.Lzero_tail:
        testq   %rcx, %rcx
        je      .Lzero_done
.Lzero1:                                /* 1 bin / step              */
        movq    %rax, (%rdi)
        addq    $8, %rdi
        decq    %rcx
        jnz     .Lzero1
.Lzero_done:

        /* -----------------------------------------------------------------
         * Phase 2: ++hist[data[i]] for i = 0 .. n-1
         * ----------------------------------------------------------------- */
        movq    %r13, %rcx              /* %rcx = n (counter)        */
        testq   %rcx, %rcx
        jle     .Ldone                  /* n <= 0: nothing to do     */

        /* scalar prologue of n mod 8 elements, so the main loop can step
           by exactly 8 elements and use one counter                          */
        movq    %rcx, %rax
        andq    $7, %rax                /* %rax = n mod 8            */
        je      .Lbody
.Lhead:
        movq    (%rbx), %rdx
        addq    $8, %rbx
        incq    (%r12,%rdx,8)
        decq    %rax
        jnz     .Lhead

.Lbody:
        shrq    $3, %rcx                /* %rcx = n / 8              */
        je      .Ldone
.Lloop:                                 /* 8 elements per iteration  */
        movq    0(%rbx), %rax
        movq    8(%rbx), %rdx
        movq    16(%rbx), %rsi
        movq    24(%rbx), %rdi
        movq    32(%rbx), %r8
        movq    40(%rbx), %r9
        movq    48(%rbx), %r10
        movq    56(%rbx), %r11

        incq    (%r12,%rax,8)
        incq    (%r12,%rdx,8)
        incq    (%r12,%rsi,8)
        incq    (%r12,%rdi,8)
        incq    (%r12,%r8,8)
        incq    (%r12,%r9,8)
        incq    (%r12,%r10,8)
        incq    (%r12,%r11,8)

        addq    $64, %rbx
        decq    %rcx
        jnz     .Lloop

.Ldone:
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
