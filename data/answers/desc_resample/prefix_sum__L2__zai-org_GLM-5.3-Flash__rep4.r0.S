# prefix_sum(long n, const long *a, long *out) -- inclusive prefix sums
# System V AMD64: rdi = n, rsi = a, rdx = out
# Computes out[i] = a[0] + ... + a[i] for 0 <= i < n.

    .text
    .globl prefix_sum
    .type  prefix_sum, @function
prefix_sum:
    # Running sum in %rax, element index in %rcx, total in %rdi.
    xorl    %eax, %eax              # acc = 0
    xorl    %ecx, %ecx              # i = 0
.Lloop:
    addq    (%rsi,%rcx,8), %rax     # acc += a[i]
    movq    %rax, (%rdx,%rcx,8)     # out[i] = acc
    incq    %rcx                    # i++
    cmpq    %rdi, %rcx
    jl      .Lloop                  # while (i < n)
    ret
.Lprefix_sum_end:
    .size prefix_sum, .Lprefix_sum_end - prefix_sum
    .section .note.GNU-stack,"",@progbits
