    .text
    .globl mm2
    .type mm2, @function
mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq 56(%rsp), %r10        # B
    movq 64(%rsp), %r11        # C
    movq 72(%rsp), %rax        # D
    leaq (,%rsi,8), %rbp       # nj*8
    xorq %r12, %r12
L1i:
    cmpq %rdi, %r12
    jge  P2
    xorq %r13, %r13
L1j:
    pxor %xmm2, %xmm2
    leaq (%r10,%r13,8), %r15
    movq %r9, %rbx
    xorq %r14, %r14
L1k:
    movsd (%rbx), %xmm3
    mulsd %xmm0, %xmm3
    mulsd (%r15), %xmm3
    addsd %xmm3, %xmm2
    addq $8, %rbx
    addq %rbp, %r15
    incq %r14
    cmpq %rdx, %r14
    jl   L1k
    movsd %xmm2, (%r8)
    addq $8, %r8
    incq %r13
    cmpq %rsi, %r13
    jl   L1j
    leaq (%r9,%rdx,8), %r9
    incq %r12
    jmp  L1i
P2:
    movq %rdi, %r12
    imulq %rsi, %r12
    shlq $3, %r12
    subq %r12, %r8             # tmp base
    leaq (,%rcx,8), %rbp       # nl*8
    xorq %r12, %r12
L2i:
    cmpq %rdi, %r12
    jge  Done
    xorq %r13, %r13
L2j:
    movsd (%rax), %xmm2
    mulsd %xmm1, %xmm2
    leaq (%r11,%r13,8), %r15
    movq %r8, %r9
    xorq %r14, %r14
L2k:
    movsd (%r9), %xmm3
    mulsd (%r15), %xmm3
    addsd %xmm3, %xmm2
    addq $8, %r9
    addq %rbp, %r15
    incq %r14
    cmpq %rsi, %r14
    jl   L2k
    movsd %xmm2, (%rax)
    addq $8, %rax
    incq %r13
    cmpq %rcx, %r13
    jl   L2j
    leaq (%r8,%rsi,8), %r8
    incq %r12
    jmp  L2i
Done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
