    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # Arguments:
    #   rdi = n
    #   rsi = a
    #   rdx = out

    xor     %rax, %rax          # running sum = 0
    mov     %rdi, %rcx          # loop counter

.Lloop:
    mov     (%rsi), %r8
    add     %r8, %rax
    mov     %rax, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .Lloop

    ret
    .size prefix_sum, .-prefix_sum
