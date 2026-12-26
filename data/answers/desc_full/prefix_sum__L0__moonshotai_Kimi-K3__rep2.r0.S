/* prefix_sum: void prefix_sum(long n, const long *a, long *out)
 *
 *   rdi = n   (n >= 1)
 *   rsi = a
 *   rdx = out
 *
 *   s = 0; for i in [0, n): s += a[i]; out[i] = s;
 */
        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        xorl    %ecx, %ecx              # s = 0
        xorl    %eax, %eax              # i = 0
.Lloop:
        addq    (%rsi,%rax,8), %rcx     # s += a[i]
        movq    %rcx, (%rdx,%rax,8)     # out[i] = s
        incq    %rax                    # i++
        cmpq    %rdi, %rax
        jb      .Lloop                  # loop while i < n
        ret
        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
