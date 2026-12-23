    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

spark_rkupdate:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 224

    # Stack: [rbp-8] to [rbp-40] saved regs, [rbp-48] onwards locals
    movsd xmm0, -48(%rbp)
    movsd xmm1, -56(%rbp)
    movsd xmm2, -64(%rbp)
    movsd xmm3, -72(%rbp)
    movsd xmm4, -80(%rbp)
    
    movq r8, xmm0
    movq r9, xmm1
    divsd xmm1, xmm0
    movsd -64(%rbp), xmm1
    mulsd xmm1, xmm0
    movsd xmm0, -88(%rbp)
    
    mov rsi, r12
    mov rdx, r13
    mov r8, r14
    mov rdi, rcx
    
    test rcx, rcx
    jz .Ldone
    xor rax, rax

.Lloop:
    mov rax, rbx
    imul rbx, rbx, 48
    mov rax, r8
    imul r8, r8, 40
    lea r9, [r8 + 40]
    
    lea rdx, [r14 + r9]
    movsd (rdx), xmm0
    movsd 8(rdx), xmm1
    movsd 16(rdx), xmm2
    movsd 24(rdx), xmm3
    movsd 32(rdx), xmm4
    movsd xmm0, -96(%rbp)
    movsd xmm1, -104(%rbp)
    movsd xmm2, -112(%rbp)
    movsd xmm3, -120(%rbp)
    movsd xmm4, -128(%rbp)
    
    lea rdx, [r14 + r8]
    movsd (rdx), xmm0
    movsd 8(rdx), xmm1
    movsd 16(rdx), xmm2
    movsd 24(rdx), xmm3
    movsd 32(rdx), xmm4
    movsd xmm0, -136(%rbp)
    movsd xmm1, -144(%rbp)
    movsd xmm2, -152(%rbp)
    movsd xmm3, -160(%rbp)
    movsd xmm4, -168(%rbp)
    
    # Density
    lea rdx, [r12 + rbx]
    movsd (rdx), xmm0
    lea rsi, [r13 + rbx]
    movsd (rsi), xmm1
    movsd -48(%rbp), xmm2
    mulsd xmm0, xmm2
    movsd -56(%rbp), xmm3
    mulsd xmm1, xmm3
    addsd xmm3, xmm2
    movsd -96(%rbp), xmm4
    movsd -136(%rbp), xmm5
    subsd xmm5, xmm4
    movsd -88(%rbp), xmm6
    mulsd xmm6, xmm4
    subsd xmm4, xmm2
    movsd -72(%rbp), xmm3
    cmpsd xmm2, xmm3
    cmovg xmm3, xmm2
    movsd xmm2, -176(%rbp)
    
    # X-mom
    lea rdx, [r12 + rbx]
    movsd 8(rdx), xmm0
    lea rsi, [r13 + rbx]
    movsd 8(rsi), xmm1
    movsd -48(%rbp), xmm2
    mulsd xmm0, xmm2
    movsd -56(%rbp), xmm3
    mulsd xmm1, xmm3
    addsd xmm3, xmm2
    movsd -104(%rbp), xmm4
    movsd -144(%rbp), xmm5
    subsd xmm5, xmm4
    movsd -88(%rbp), xmm6
    mulsd xmm6, xmm4
    subsd xmm4, xmm2
    divsd -176(%rbp), xmm2
    movsd xmm2, -184(%rbp)
    
    # Y-mom
    lea rdx, [r12 + rbx]
    movsd 16(rdx), xmm0
    lea rsi, [r13 + rbx]
    movsd 16(rsi), xmm1
    movsd -48(%rbp), xmm2
    mulsd xmm0, xmm2
    movsd -56(%rbp), xmm3
    mulsd xmm1, xmm3
    addsd xmm3, xmm2
    movsd -112(%rbp), xmm4
    movsd -152(%rbp), xmm5
    subsd xmm5, xmm4
    movsd -88(%rbp), xmm6
    mulsd xmm6, xmm4
    subsd xmm4, xmm2
    divsd -176(%rbp), xmm2
    movsd xmm2, -192(%rbp)
    
    # Z-mom
    lea rdx, [r12 + rbx]
    movsd 24(rdx), xmm0
    lea rsi, [r13 + rbx]
    movsd 24(rsi), xmm1
    movsd -48(%rbp), xmm2
    mulsd xmm0, xmm2
    movsd -56(%rbp), xmm3
    mulsd xmm1, xmm3
    addsd xmm3, xmm2
    movsd -120(%rbp), xmm4
    movsd -160(%rbp), xmm5
    subsd xmm5, xmm4
    movsd -88(%rbp), xmm6
    mulsd xmm6, xmm4
    subsd xmm4, xmm2
    divsd -176(%rbp), xmm2
    movsd xmm2, -200(%rbp)
    
    # Energy
    lea rdx, [r12 + rbx]
    movsd 32(rdx), xmm0
    lea rsi, [r13 + rbx]
    movsd 32(rsi), xmm1
    movsd -48(%rbp), xmm2
    mulsd xmm0, xmm2
    movsd -56(%rbp), xmm3
    mulsd xmm1, xmm3
    addsd xmm3, xmm2
    movsd -128(%rbp), xmm4
    movsd -168(%rbp), xmm5
    subsd xmm5, xmm4
    movsd -88(%rbp), xmm6
    mulsd xmm6, xmm4
    subsd xmm4, xmm2
    divsd -176(%rbp), xmm2
    movsd -80(%rbp), xmm3
    cmpsd xmm2, xmm3
    cmovg xmm3, xmm2
    movsd xmm2, -208(%rbp)
    
    # E-int
    movsd -184(%rbp), xmm0
    mulsd xmm0, xmm0
    movsd -192(%rbp), xmm1
    mulsd xmm1, xmm1
    addsd xmm1, xmm0
    movsd -200(%rbp), xmm2
    mulsd xmm2, xmm2
    addsd xmm2, xmm0
    # Load 0.5
    movq $0x3FE0000000000000, xmm3
    mulsd xmm3, xmm0
    movsd -208(%rbp), xmm1
    subsd xmm0, xmm1
    movsd -80(%rbp), xmm2
    cmpsd xmm1, xmm2
    cmovg xmm2, xmm1
    movsd xmm1, -216(%rbp)
    
    # Store
    lea rdx, [r13 + rbx]
    movsd -176(%rbp), xmm0
    movsd xmm0, (rdx)
    movsd -184(%rbp), xmm1
    movsd xmm1, 8(rdx)
    movsd -192(%rbp), xmm2
    movsd xmm2, 16(rdx)
    movsd -200(%rbp), xmm3
    movsd xmm3, 24(rdx)
    movsd -208(%rbp), xmm4
    movsd xmm4, 32(rdx)
    movsd -216(%rbp), xmm5
    movsd xmm5, 40(rdx)
    
    dec rcx
    jz .Ldone
    inc rax
    jmp .Lloop

.Ldone:
    add rsp, 224
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

    .size spark_rkupdate, .-spark_rkupdate
