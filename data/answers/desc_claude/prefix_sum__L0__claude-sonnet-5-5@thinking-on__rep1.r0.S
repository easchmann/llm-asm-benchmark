    .text
    .globl prefix_sum
    .type prefix_sum, @function
# void prefix_sum(long n /*rdi*/, const long *a /*rsi*/, long *out /*rdx*/)
prefix_sum:
    xorl    %eax, %eax          # running sum s = 0
    movq    %rdi, %rcx          # remaining count
    shrq    $2, %rcx            # number of 4-element blocks
    jz      .Ltail

.Lloop4:
    addq    (%rsi), %rax
    movq    %rax, (%rdx)
    addq    8(%rsi), %rax
    movq    %rax, 8(%rdx)
    addq    16(%rsi), %rax
    movq    %rax, 16(%rdx)
    addq    24(%rsi), %rax
    movq    %rax, 24(%rdx)
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lloop4

.Ltail:
    andl    $3, %edi            # leftover elements (0..3)
    jz      .Ldone

.Lloop1:
    addq    (%rsi), %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decl    %edi
    jnz     .Lloop1

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
