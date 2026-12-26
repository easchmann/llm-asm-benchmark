    .text
    .globl gemm
    .type gemm, @function
gemm:
    push %rbx
    shl $3, %rsi                 # rsi = nj*8 (B row stride in bytes)
.Li:
    mov %r9, %rbx                # column pointer into B
    mov %rsi, %r10
    shr $3, %r10                 # j counter = nj
.Lj:
    xorpd %xmm2, %xmm2
    mov %rbx, %r11
    xor %eax, %eax
.Lk:
    movsd (%r8,%rax,8), %xmm3
    mulsd (%r11), %xmm3
    addsd %xmm3, %xmm2
    add %rsi, %r11
    inc %rax
    cmp %rdx, %rax
    jne .Lk
    mulsd %xmm0, %xmm2           # alpha * sum
    movsd (%rcx), %xmm3
    mulsd %xmm1, %xmm3           # beta * C
    addsd %xmm3, %xmm2
    movsd %xmm2, (%rcx)
    add $8, %rcx
    add $8, %rbx
    dec %r10
    jnz .Lj
    lea (%r8,%rdx,8), %r8        # next row of A
    dec %rdi
    jnz .Li
    pop %rbx
    ret
    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
