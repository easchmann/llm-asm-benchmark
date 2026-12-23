/* histogram(long n, const long *data, long nbins, long *hist)
 *
 * rdi = n
 * rsi = data
 * rdx = nbins
 * rcx = hist
 */

        .text
        .globl  histogram
        .type   histogram, @function

histogram:
        pushq           %rbx
        pushq           %rbp

        movq            %rdi, %rbx              /* rbx = n        (preserved) */
        movq            %rcx, %rbp              /* rbp = hist     (preserved) */

        /* ---------------- zero hist[0 .. nbins-1] ---------------- */
        vpxor           %xmm0, %xmm0, %xmm0
        xorl            %eax, %eax              /* b = 0 */

        movq            %rdx, %r8
        andq            $-16, %r8
        jz              .Lzero_tail_check

.Lzero16:
        vmovdqu         %ymm0,   (%rbp,%rax,8)
        vmovdqu         %ymm0, 32(%rbp,%rax,8)
        vmovdqu         %ymm0, 64(%rbp,%rax,8)
        vmovdqu         %ymm0, 96(%rbp,%rax,8)
        addq            $16, %rax
        cmpq            %r8, %rax
        jb              .Lzero16

        jmp             .Lzero_tail_check

.Lzero_tail:
        movq            $0, (%rbp,%rax,8)
        addq            $1, %rax
.Lzero_tail_check:
        cmpq            %rdx, %rax
        jb              .Lzero_tail

        vzeroupper

        /* ---------------- accumulate ---------------- */
        testq           %rbx, %rbx
        jle             .Ldone

        movq            %rbx, %r8
        andq            $-4, %r8                /* unrolled trip count */
        xorl            %eax, %eax              /* i = 0 */
        testq           %r8, %r8
        jz              .Lacc_tail_check

.Lacc4:
        movq              (%rsi,%rax,8), %r9
        movq             8(%rsi,%rax,8), %r10
        movq            16(%rsi,%rax,8), %r11
        movq            24(%rsi,%rax,8), %rcx

        leaq            (%rbp,%r9,8),  %r9
        leaq            (%rbp,%r10,8), %r10
        leaq            (%rbp,%r11,8), %r11
        leaq            (%rbp,%rcx,8), %rcx

        addq            $1, (%r9)
        addq            $1, (%r10)
        addq            $1, (%r11)
        addq            $1, (%rcx)

        addq            $4, %rax
        cmpq            %r8, %rax
        jb              .Lacc4

        jmp             .Lacc_tail_check

.Lacc_tail:
        movq            (%rsi,%rax,8), %r9
        addq            $1, (%rbp,%r9,8)
        addq            $1, %rax
.Lacc_tail_check:
        cmpq            %rbx, %rax
        jb              .Lacc_tail

.Ldone:
        popq            %rbp
        popq            %rbx
        ret

        .size   histogram, .-histogram
        .section        .note.GNU-stack,"",@progbits
