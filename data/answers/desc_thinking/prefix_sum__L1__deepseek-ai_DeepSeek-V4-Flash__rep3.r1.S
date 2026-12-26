    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    # Use r8 as carry, rcx as index, rax as temp.

    xor     %r8, %r8            # carry = 0
    xor     %ecx, %ecx          # i = 0

.Lloop:
    cmp     %rdi, %rcx
    jge     .Lend
    mov     (%rsi,%rcx,8), %rax # a[i]
    add     %r8, %rax           # sum = carry + a[i]
    mov     %rax, (%rdx,%rcx,8) # out[i] = sum
    mov     %rax, %r8           # carry = sum
    inc     %rcx
    jmp     .Lloop

.Lend:
    ret
    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
