.section .rodata
.align 8
const_0_5:
    .double 0.5
const_neg_one:
    .double -1.0

.text
.globl spark_rkupdate

spark_rkupdate:
    pushq %rbp
    movq %rsp, %rbp
    subq $0x100, %rsp
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    
    # Save FP arguments
    movsd %xmm0, (%rsp)
    movsd %xmm1, 8(%rsp)
    movsd %xmm2, 16(%rsp)
    movsd %xmm3, 24(%rsp)
    movsd %xmm4, 32(%rsp)
    movsd %xmm5, 40(%rsp)
    movsd %xmm6, 48(%rsp)
    
    # Precompute -c3*dt/dx
    movsd %xmm0, %xmm7
    divsd 8(%rsp), %xmm7
    movsd const_neg_one(%rip), %xmm8
    mulsd %xmm8, %xmm7
    mulsd 32(%rsp), %xmm7
    movsd %xmm7, 56(%rsp)
    
    testq %rdi, %rdi
    jz .Lend
    
    xorq %r12, %r12
    movsd const_0_5(%rip), %xmm10
    
.Lloop:
    cmpq %rdi, %r12
    jge .Lend
    
    movq %r12, %rax
    imulq $48, %rax
    movq %r12, %rbx
    imulq $40, %rbx
    
    # Load s0[i]
    movsd (%rsi, %rax), %xmm0
    movsd 8(%rsi, %rax), %xmm1
    movsd 16(%rsi, %rax), %xmm2
    movsd 24(%rsi, %rax), %xmm3
    movsd 32(%rsi, %rax), %xmm4
    
    movsd %xmm0, 64(%rsp)
    movsd %xmm1, 72(%rsp)
    movsd %xmm2, 80(%rsp)
    movsd %xmm3, 88(%rsp)
    movsd %xmm4, 96(%rsp)
    
    # Load s[i]
    movsd (%rdx, %rax), %xmm5
    movsd 8(%rdx, %rax), %xmm6
    movsd 16(%rdx, %rax), %xmm7
    movsd 24(%rdx, %rax), %xmm8
    movsd 32(%rdx, %rax), %xmm9
    
    movsd %xmm5, 104(%rsp)
    movsd %xmm6, 112(%rsp)
    movsd %xmm7, 120(%rsp)
    movsd %xmm8, 128(%rsp)
    movsd %xmm9, 136(%rsp)
    
    # Compute W[0]
    movsd 64(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    movsd 104(%rsp), %xmm1
    mulsd 24(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd (%rcx, %rbx), %xmm2
    movsd 40(%rcx, %rbx), %xmm1
    subsd %xmm2, %xmm1
    mulsd 56(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 144(%rsp)
    
    # Compute W[1]
    movsd 64(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    movsd 104(%rsp), %xmm1
    mulsd 112(%rsp), %xmm1
    mulsd 24(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 8(%rcx, %rbx), %xmm2
    movsd 48(%rcx, %rbx), %xmm1
    subsd %xmm2, %xmm1
    mulsd 56(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 152(%rsp)
    
    # Compute W[2]
    movsd 64(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    movsd 104(%rsp), %xmm1
    mulsd 120(%rsp), %xmm1
    mulsd 24(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 16(%rcx, %rbx), %xmm2
    movsd 56(%rcx, %rbx), %xmm1
    subsd %xmm2, %xmm1
    mulsd 56(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 160(%rsp)
    
    # Compute W[3]
    movsd 64(%rsp), %xmm0
    mulsd 88(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    movsd 104(%rsp), %xmm1
    mulsd 128(%rsp), %xmm1
    mulsd 24(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rcx, %rbx), %xmm2
    movsd 64(%rcx, %rbx), %xmm1
    subsd %xmm2, %xmm1
    mulsd 56(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 168(%rsp)
    
    # Compute W[4]
    movsd 64(%rsp), %xmm0
    mulsd 96(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    movsd 104(%rsp), %xmm1
    mulsd 136(%rsp), %xmm1
    mulsd 24(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 32(%rcx, %rbx), %xmm2
    movsd 72(%rcx, %rbx), %xmm1
    subsd %xmm2, %xmm1
    mulsd 56(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 176(%rsp)
    
    # Compute rho' = max(W[0], smalldens)
    movsd 144(%rsp), %xmm0
    movsd 40(%rsp), %xmm1
    comisd %xmm1, %xmm0
    ja .Lrho_ok
    movsd %xmm1, %xmm0
.Lrho_ok:
    movsd %xmm0, %xmm11
    
    # Compute velocities
    movsd 152(%rsp), %xmm1
    divsd %xmm11, %xmm1
    movsd %xmm1, %xmm12
    
    movsd 160(%rsp), %xmm1
    divsd %xmm11, %xmm1
    movsd %xmm1, %xmm13
    
    movsd 168(%rsp), %xmm1
    divsd %xmm11, %xmm1
    movsd %xmm1, %xmm14
    
    # Compute E' = max(W[4]/rho', smalle)
    movsd 176(%rsp), %xmm1
    divsd %xmm11, %xmm1
    movsd 48(%rsp), %xmm2
    comisd %xmm2, %xmm1
    ja .LE_ok
    movsd %xmm2, %xmm1
.LE_ok:
    movsd %xmm1, %xmm15
    
    # Compute e'
    movsd %xmm12, %xmm0
    mulsd %xmm12, %xmm0
    movsd %xmm13, %xmm1
    mulsd %xmm13, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm14, %xmm1
    mulsd %xmm14, %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm10, %xmm0
    
    movsd %xmm15, %xmm1
    subsd %xmm0, %xmm1
    
    movsd 48(%rsp), %xmm2
    comisd %xmm2, %xmm1
    ja .Le_ok
    movsd %xmm2, %xmm1
.Le_ok:
    movsd %xmm1, %xmm9
    
    # Store results
    movsd %xmm11, (%rdx, %rax)
    movsd %xmm12, 8(%rdx, %rax)
    movsd %xmm13, 16(%rdx, %rax)
    movsd %xmm14, 24(%rdx, %rax)
    movsd %xmm15, 32(%rdx, %rax)
    movsd %xmm9, 40(%rdx, %rax)
    
    incq %r12
    jmp .Lloop
    
.Lend:
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    addq $0x100, %rsp
    popq %rbp
    ret
