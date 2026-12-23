# void prefix_sum(long n, const long *a, long *out)
# GNU assembler, AT&T syntax, x86-64 System V Linux

    .text
    .globl prefix_sum
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    # rcx = index i, rax = running sum
    xor     %rax, %rax              # s = 0
    xor     %rcx, %rcx              # i = 0
.Lloop:
    cmp     %rdi, %rcx              # compare i with n
    jge     .Ldone                  # if i >= n, finished
    add     (%rsi,%rcx,8), %rax     # s += a[i]
    mov     %rax, (%rdx,%rcx,8)     # out[i] = s
    inc     %rcx                    # ++i
    jmp     .Lloop
.Ldone:
    ret
