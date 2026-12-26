.globl prefix_sum
    .text
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xor    %eax, %eax          # s = 0
    xor    %ecx, %ecx          # i = 0
    mov    %rdx, %r8           # save out pointer

.Lloop:
    cmp    %rdi, %rcx          # if i >= n, done
    jge    .Lend
    mov    (%rsi,%rcx,8), %r9  # a[i]
    add    %r9, %rax           # s += a[i]
    mov    %rax, (%r8,%rcx,8)  # out[i] = s
    inc    %rcx
    jmp    .Lloop
.Lend:
    ret
