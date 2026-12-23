    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    test    rdi, rdi
    jz      .Ldone
    xor     rax, rax
.Lloop:
    add     rax, [rsi]
    mov     [rdx], rax
    add     rsi, $8
    add     rdx, $8
    dec     rdi
    jnz     .Lloop
.Ldone:
    ret
