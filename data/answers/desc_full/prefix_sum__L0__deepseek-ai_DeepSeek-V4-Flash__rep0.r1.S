    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    test %rdi, %rdi
    jle .Ldone              # if n <= 0, nothing to do

    # Main loop: scalar implementation for clarity and correctness
    xor %r9, %r9            # s = 0
    xor %rcx, %rcx          # i = 0
.Lloop:
    mov (%rsi,%rcx,8), %rax
    add %rax, %r9
    mov %r9, (%rdx,%rcx,8)
    inc %rcx
    cmp %rcx, %rdi
    jne .Lloop
    ret

.Ldone:
    ret

.size prefix_sum, .-prefix_sum
