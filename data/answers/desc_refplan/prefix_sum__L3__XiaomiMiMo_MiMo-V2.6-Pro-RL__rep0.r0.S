# void prefix_sum(long n, const long *a, long *out)
#
# System V x86-64: n in %rdi, a in %rsi, out in %rdx.
# Computes an inclusive prefix sum: out[i] = a[0] + ... + a[i].
# The outputs form a strict recurrence (each depends on the previous one),
# so a straightforward scalar loop is used.

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        xorl    %eax, %eax          # rax = running sum = 0
        xorl    %ecx, %ecx          # rcx = i = 0

.Lloop:
        cmpq    %rdi, %rcx          # compare i with n
        jge     .Ldone              # while (i < n)
        addq    (%rsi,%rcx,8), %rax # rax += a[i]
        movq    %rax, (%rdx,%rcx,8) # out[i] = rax
        incq    %rcx                # ++i
        jmp     .Lloop

.Ldone:
        ret

        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
