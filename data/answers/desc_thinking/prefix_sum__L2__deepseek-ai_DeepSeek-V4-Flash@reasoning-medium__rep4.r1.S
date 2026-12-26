    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    xorl %r8d, %r8d          // total = 0
    movq %rdi, %rcx           // rcx = n

    .p2align 4
.Lloop:
    cmpq $2, %rcx
    jb .Ltail

    movdqu (%rsi), %xmm0      // xmm0 = [a[i], a[i+1]]
    movdqa %xmm0, %xmm1
    pslldq $8, %xmm1          // xmm1 = [0, a[i]]
    paddq %xmm1, %xmm0        // xmm0 = [a[i], a[i] + a[i+1]]

    movq %r8, %xmm1
    punpcklqdq %xmm1, %xmm1   // xmm1 = [total, total]
    paddq %xmm1, %xmm0        // [total+a[i], total+a[i]+a[i+1]]

    movdqu %xmm0, (%rdx)      // store two results

    movhlps %xmm0, %xmm0
    movq %xmm0, %r8           // total = high element

    addq $16, %rsi
    addq $16, %rdx
    subq $2, %rcx
    jmp .Lloop

.Ltail:
    cmpq $1, %rcx
    jne .Ldone
    movq (%rsi), %rax
    addq %r8, %rax
    movq %rax, (%rdx)

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum
