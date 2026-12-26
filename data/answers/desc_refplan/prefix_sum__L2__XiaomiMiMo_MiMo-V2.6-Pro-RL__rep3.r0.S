# prefix_sum: out[i] = sum_{j=0..i} a[j],  0 <= i < n
#
# System V: rdi = n, rsi = a, rdx = out
# rcx = index i, rax = running sum
# All registers used are caller-saved; nothing is saved or restored.

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        xorq    %rcx, %rcx              # i = 0
        xorq    %rax, %rax              # running sum = 0

.Lloop:
        cmpq    %rdi, %rcx              # while (i < n)
        jge     .Ldone

        addq    (%rsi,%rcx,8), %rax     # sum += a[i]
        movq    %rax, (%rdx,%rcx,8)     # out[i] = sum
        incq    %rcx                    # ++i
        jmp     .Lloop

.Ldone:
        ret
        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
