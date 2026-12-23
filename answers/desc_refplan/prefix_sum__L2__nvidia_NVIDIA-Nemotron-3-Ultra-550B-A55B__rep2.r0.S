.section .text
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    /* rdi = n, rsi = a, rdx = out */
    xorq    %rax, %rax        /* running sum = 0 */
    xorq    %rcx, %rcx        /* index i = 0 */

.Lloop:
    movq    (%rsi, %rcx, 8), %r8   /* load a[i] */
    addq    %r8, %rax              /* sum += a[i] */
    movq    %rax, (%rdx, %rcx, 8)  /* store sum to out[i] */
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

    ret

.size prefix_sum, .-prefix_sum
