    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xor    %eax, %eax          # sum = 0
    xor    %ecx, %ecx          # i = 0

.Lloop:
    cmp    %rdi, %rcx          # i >= n?
    jge    .Ldone
    mov    (%rsi,%rcx,8), %r8  # load a[i]
    add    %r8, %rax           # sum += a[i]
    mov    %rax, (%rdx,%rcx,8) # out[i] = sum
    inc    %rcx
    jmp    .Lloop

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum
