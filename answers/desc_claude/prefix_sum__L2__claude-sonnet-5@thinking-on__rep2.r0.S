.globl prefix_sum
.type prefix_sum,@function

prefix_sum:
    xor     %rax, %rax      # running sum
    xor     %rcx, %rcx      # index i

.Lloop:
    cmp     %rdi, %rcx
    jge     .Ldone

    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)

    inc     %rcx
    jmp     .Lloop

.Ldone:
    ret

.size prefix_sum, .-prefix_sum
