# void prefix_sum(long n, const long *a, long *out)
# System V AMD64: rdi = n, rsi = a, rdx = out
#
# The loop carries one running sum, so each add waits on the previous one.
# A scalar loop unrolled by 4 is therefore close to optimal and avoids
# shuffle overhead.

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
    .p2align 4
prefix_sum:
    xorl    %eax, %eax              # s = 0
    movq    %rdi, %rcx
    shrq    $2, %rcx                # rcx = n / 4
    jz      .Ltail

    .p2align 4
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
    andq    $3, %rdi                # remaining n % 4 elements
    jz      .Ldone

.Lloop1:
    addq    (%rsi), %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop1

.Ldone:
    ret
    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
