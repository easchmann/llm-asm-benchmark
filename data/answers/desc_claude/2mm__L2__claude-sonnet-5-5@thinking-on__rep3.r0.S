    .text
    .globl mm2
    .type mm2, @function
mm2:
    movq 8(%rsp), %r10          # B
    movq 16(%rsp), %r11         # C
    movq 24(%rsp), %rax         # D
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq %r8, %rbp              # tmp base

    # Phase 1: tmp = alpha * A * B
    xorl %ebx, %ebx
.L1i:
    cmpq %rdi, %rbx
    jge .L1done
    movq %rbx, %r14
    imulq %rdx, %r14
    leaq (%r9,%r14,8), %r14     # A row i
    xorl %r12d, %r12d
.L1j:
    cmpq %rsi, %r12
    jge .L1inext
    xorpd %xmm2, %xmm2
    leaq (%r10,%r12,8), %r15    # B column j
    xorl %r13d, %r13d
.L1k:
    cmpq %rdx, %r13
    jge .L1kend
    movsd (%r14,%r13,8), %xmm3
    mulsd (%r15), %xmm3
    addsd %xmm3, %xmm2
    leaq (%r15,%rsi,8), %r15
    incq %r13
    jmp .L1k
.L1kend:
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%r8)
    addq $8, %r8
    incq %r12
    jmp .L1j
.L1inext:
    incq %rbx
    jmp .L1i
.L1done:

    # Phase 2: D = tmp * C + beta * D
    xorl %ebx, %ebx
.L2i:
    cmpq %rdi, %rbx
    jge .L2done
    movq %rbx, %r14
    imulq %rsi, %r14
    leaq (%rbp,%r14,8), %r14    # tmp row i
    xorl %r12d, %r12d
.L2l:
    cmpq %rcx, %r12
    jge .L2inext
    xorpd %xmm2, %xmm2
    leaq (%r11,%r12,8), %r15    # C column l
    xorl %r13d, %r13d
.L2j:
    cmpq %rsi, %r13
    jge .L2jend
    movsd (%r14,%r13,8), %xmm3
    mulsd (%r15), %xmm3
    addsd %xmm3, %xmm2
    leaq (%r15,%rcx,8), %r15
    incq %r13
    jmp .L2j
.L2jend:
    movsd (%rax), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%rax)
    addq $8, %rax
    incq %r12
    jmp .L2l
.L2inext:
    incq %rbx
    jmp .L2i
.L2done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
