    .text
    .globl mm2
    .type mm2, @function
mm2:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    movq 40(%rsp), %r10        # B
    movq 48(%rsp), %r11        # C
    # Phase 1: tmp = alpha * A * B
    xorq %r12, %r12
.Li1:
    xorq %r13, %r13
.Lj1:
    leaq (%r10,%r13,8), %r14
    movq %r9, %rax
    xorpd %xmm2, %xmm2
    movq %rdx, %rbx
.Lk1:
    movsd (%rax), %xmm3
    mulsd (%r14), %xmm3
    addsd %xmm3, %xmm2
    addq $8, %rax
    leaq (%r14,%rsi,8), %r14
    decq %rbx
    jnz .Lk1
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%r8)
    addq $8, %r8
    incq %r13
    cmpq %rsi, %r13
    jb .Lj1
    leaq (%r9,%rdx,8), %r9
    incq %r12
    cmpq %rdi, %r12
    jb .Li1
    # reset r8 to tmp base
    movq %rdi, %rax
    imulq %rsi, %rax
    shlq $3, %rax
    subq %rax, %r8
    movq 56(%rsp), %r9         # D
    # Phase 2: D = beta*D + tmp*C
    xorq %r12, %r12
.Li2:
    xorq %r13, %r13
.Lj2:
    leaq (%r11,%r13,8), %r14
    movq %r8, %rax
    xorpd %xmm2, %xmm2
    movq %rsi, %rbx
.Lk2:
    movsd (%rax), %xmm3
    mulsd (%r14), %xmm3
    addsd %xmm3, %xmm2
    addq $8, %rax
    leaq (%r14,%rcx,8), %r14
    decq %rbx
    jnz .Lk2
    movsd (%r9,%r13,8), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r9,%r13,8)
    incq %r13
    cmpq %rcx, %r13
    jb .Lj2
    leaq (%r9,%rcx,8), %r9
    leaq (%r8,%rsi,8), %r8
    incq %r12
    cmpq %rdi, %r12
    jb .Li2
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
