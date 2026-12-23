/* void popcount(long n, const unsigned long *a, long *counts) */
/* n -> rdi, a -> rsi, counts -> rdx */

.globl popcount
.text
.p2align 4
popcount:
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %rcx, %rcx          /* index i = 0 */

.Lloop:
    movq    (%rsi,%rcx,8), %rax
    popcntq %rax, %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret
