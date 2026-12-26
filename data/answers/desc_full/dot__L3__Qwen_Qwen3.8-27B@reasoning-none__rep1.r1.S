    .globl dot
    .type dot, @function

dot:
    # %rdi = n, %rsi = x, %rdx = y
    # Return result in %xmm0

    push %rbx
    push %r12
    push %r13
    push %r14

    mov %rsi, %r12
    mov %rdx, %r13
    mov %rdi, %r14

    xorpd %xmm0, %xmm0
    xorpd %xmm1, %xmm1
    xorpd %xmm2, %xmm2  # tail accumulator

    mov %r14, %rax
    shr $2, %rax
    test %rax, %rax
    jz .Ltail_start

    mov %r12, %rbx

.Lmain:
    movapd 0(%rbx), %xmm4
    movapd 16(%rbx), %xmm5
    movapd 0(%r13), %xmm6
    movapd 16(%r13), %xmm7

    mulpd %xmm6, %xmm4
    addpd %xmm0, %xmm4
    movapd %xmm4, %xmm0

    mulpd %xmm7, %xmm5
    addpd %xmm1, %xmm5
    movapd %xmm5, %xmm1

    add $32, %rbx
    add $32, %r13
    dec %rax
    jnz .Lmain

    mov %rbx, %r12
.Ltail_start:
    mov %r14, %rax
    and $3, %rax
    test %rax, %rax
    jz .Lfinish

.Ltail:
    movsd (%r12), %xmm4
    movsd (%r13), %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm2
    add $8, %r12
    add $8, %r13
    dec %rax
    jnz .Ltail

.Lfinish:
    # Sum lanes of xmm0: xmm0.lane0 + xmm0.lane1
    movhlps %xmm0, %xmm3
    addpd %xmm3, %xmm0
    # Sum lanes of xmm1: xmm1.lane0 + xmm1.lane1
    movhlps %xmm1, %xmm3
    addpd %xmm3, %xmm1
    # Combine: (xmm0.lane0) + (xmm1.lane0) + xmm2.lane0
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0

    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
