    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # Arguments:
    #   rdi = n (long)
    #   rsi = a (pointer to const long)
    #   rdx = out (pointer to long)

    # Simple scalar implementation for correctness
    # Use rcx as running sum, rax as loop index
    xor    %ecx, %ecx              # running sum = 0
    xor    %eax, %eax              # i = 0

.Lloop:
    cmp    %rdi, %rax              # i < n ?
    jge    .Ldone
    mov    (%rsi,%rax,8), %r8      # load a[i]
    add    %r8, %rcx               # running sum += a[i]
    mov    %rcx, (%rdx,%rax,8)     # out[i] = running sum
    inc    %rax                    # i++
    jmp    .Lloop

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum
