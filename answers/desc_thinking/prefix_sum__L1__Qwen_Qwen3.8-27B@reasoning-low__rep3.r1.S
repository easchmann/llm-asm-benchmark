.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    test    %rdi, %rdi
    jz      .Ldone
    xor     %rax, %rax
.Lloop:
    add     (%rsi), %rax
    mov     %rax, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .Lloop
.Ldone:
    ret
