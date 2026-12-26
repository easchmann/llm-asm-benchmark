.globl ni_faceflux
ni_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    subq $2048, %rsp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r12
    movq %rsi, %r13
    movq %rdx, %r14
    movq %r8, %r15
    movq %rcx, %rbx
    
    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)
    movsd %xmm2, -24(%rbp)
    movsd %xmm3, -32(%rbp)
    
    xorpd %xmm15, %xmm15
    xorq %r8, %r8
    
.face_loop:
    cmpq %r12, %r8
    jg .end
    
    movq %r8, %rax
    decq %rax
    movq %r8, %r9
    
    # Get cell indices
    movq %rax, %rcx
    addq $3, %rcx
    imulq $56, %rcx
    
    movq %r9, %rdx
    addq $3, %rdx
    imulq $56, %rdx
    
    # Load states A and B
    movsd (%r13,%rcx), %xmm0
    movsd 8(%r13,%rcx), %xmm1
    movsd 32(%r13,%rcx), %xmm2
    movsd 40(%r13,%rcx), %xmm3
    movsd 48(%r13,%rcx), %xmm4
    
    movsd (%r13,%rdx), %xmm5
    movsd 8(%r13,%rdx), %xmm6
    movsd 32(%r13,%rdx), %xmm7
    movsd 40(%r13,%rdx), %xmm8
    movsd 48(%r13,%rdx), %xmm9
    
    # Apply floors
    maxsd -16(%rbp), %xmm0
    maxsd -16(%rbp), %xmm5
    maxsd -24(%rbp), %xmm2
    maxsd -24(%rbp), %xmm7
    
    # Check tiny condition
    movsd -8(%rbp), %xmm10
    ucomisd %xmm10, %xmm0
    jbe .zero_f
    ucomisd %xmm10, %xmm2
    jbe .zero_f
    ucomisd %xmm10, %xmm5
    jbe .zero_f
    ucomisd %xmm10, %xmm7
    jbe .zero_f
    
    # Compute sound speeds
    movsd %xmm3, %xmm11
    mulsd %xmm2, %xmm11
    divsd %xmm0, %xmm11
    sqrtsd %xmm11, %xmm11
    
    movsd %xmm8, %xmm12
    mulsd %xmm7, %xmm12
    divsd %xmm5, %xmm12
    sqrtsd %xmm12, %xmm12
    
    # Wave speeds
    movsd %xmm1, %xmm13
    subsd %xmm11, %xmm13
    movsd %xmm6, %xmm14
    subsd %xmm12, %xmm14
    minsd %xmm14, %xmm13
    
    movsd %xmm1, %xmm14
    addsd %xmm11, %xmm14
    maxsd %xmm14, %xmm11
    
    # Compute fluxes - left state
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, -800(%rbp)
    
    movsd %xmm1, %xmm14
    mulsd %xmm1, %xmm14
    mulsd %xmm0, %xmm14
    addsd %xmm2, %xmm14
    movsd %xmm14, -792(%rbp)
    
    movsd %xmm15, -784(%rbp)
    movsd %xmm15, -776(%rbp)
    
    movsd %xmm4, %xmm14
    movsd %xmm1, %xmm11
    mulsd %xmm1, %xmm11
    movsd $0.5, %xmm12
    mulsd %xmm12, %xmm11
    mulsd %xmm0, %xmm11
    addsd %xmm11, %xmm14
    addsd %xmm2, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, -768(%rbp)
    
    # Write flux
    movq %r15, %rax
    movq %r8, %rcx
    imulq $40, %rcx
    
    movsd -800(%rbp), %xmm0
    movsd %xmm0, (%rax,%rcx)
    movsd -792(%rbp), %xmm0
    movsd %xmm0, 8(%rax,%rcx)
    movsd %xmm15, 16(%rax,%rcx)
    movsd %xmm15, 24(%rax,%rcx)
    movsd -768(%rbp), %xmm0
    movsd %xmm0, 32(%rax,%rcx)
    
    incq %r8
    jmp .face_loop
    
.zero_f:
    movq %r15, %rax
    movq %r8, %rcx
    imulq $40, %rcx
    movsd %xmm15, (%rax,%rcx)
    movsd %xmm15, 8(%rax,%rcx)
    movsd %xmm15, 16(%rax,%rcx)
    movsd %xmm15, 24(%rax,%rcx)
    movsd %xmm15, 32(%rax,%rcx)
    
    incq %r8
    jmp .face_loop
    
.end:
    addq $2048, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq
