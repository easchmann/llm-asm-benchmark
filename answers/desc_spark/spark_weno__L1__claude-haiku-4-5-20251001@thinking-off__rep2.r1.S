.globl spark_weno

.section .rodata
.align 32
const_13_12: .double 1.0833333333333333
const_1_4: .double 0.25
const_1_6: .double 0.16666666666666666
const_eps: .double 1.0e-36

.text
spark_weno:
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r8
    mov %r8, %r9
    mov %rdi, %rax
    mov 16(%rbp), %r10
    
    movsd %r8, -8(%rbp)
    movsd %r9, -16(%rbp)
    
    xor %r11, %r11
    
.loop_i:
    cmp %r12, %r11
    jge .done
    
    movsd (%r14,%r11,8), %xmm14
    
    xor %r10, %r10
    
.loop_v:
    cmp $7, %r10
    jge .next_i
    
    mov %r11, %rax
    sub $2, %rax
    imul $7, %rax
    add %r10, %rax
    movsd (%r13,%rax,8), %xmm0
    
    mov %r11, %rax
    sub $1, %rax
    imul $7, %rax
    add %r10, %rax
    movsd (%r13,%rax,8), %xmm1
    
    mov %r11, %rax
    imul $7, %rax
    add %r10, %rax
    movsd (%r13,%rax,8), %xmm2
    
    mov %r11, %rax
    add $1, %rax
    imul $7, %rax
    add %r10, %rax
    movsd (%r13,%rax,8), %xmm3
    
    mov %r11, %rax
    add $2, %rax
    imul $7, %rax
    add %r10, %rax
    movsd (%r13,%rax,8), %xmm4
    
    movsd %xmm0, %xmm5
    movsd $2.0, %xmm6
    movsd %xmm1, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm2, %xmm5
    movsd %xmm5, %xmm7
    mulsd %xmm7, %xmm7
    movsd const_13_12(%rip), %xmm8
    mulsd %xmm7, %xmm8
    
    movsd %xmm0, %xmm6
    movsd $4.0, %xmm7
    mulsd %xmm1, %xmm7
    subsd %xmm7, %xmm6
    movsd $3.0, %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm6, %xmm6
    movsd const_1_4(%rip), %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm8
    movsd %xmm8, -24(%rbp)
    
    movsd %xmm1, %xmm5
    movsd $2.0, %xmm6
    mulsd %xmm2, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm6, %xmm6
    movsd const_13_12(%rip), %xmm7
    mulsd %xmm6, %xmm7
    
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    movsd const_1_4(%rip), %xmm8
    mulsd %xmm6, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, -32(%rbp)
    
    movsd %xmm2, %xmm5
    movsd $2.0, %xmm6
    mulsd %xmm3, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm6, %xmm6
    movsd const_13_12(%rip), %xmm7
    mulsd %xmm6, %xmm7
    
    movsd $3.0, %xmm6
    mulsd %xmm2, %xmm6
    movsd $4.0, %xmm8
    mulsd %xmm3, %xmm8
    subsd %xmm8, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm6, %xmm6
    movsd const_1_4(%rip), %xmm8
    mulsd %xmm6, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, -40(%rbp)
    
    movsd -24(%rbp), %xmm5
    movsd -40(%rbp), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm5, %xmm6
    xorpd %xmm7, %xmm7
    subsd %xmm6, %xmm7
    cmpsd $1, %xmm6, %xmm7
    andpd %xmm7, %xmm6
    movsd %xmm6, -48(%rbp)
    
    movsd -24(%rbp), %xmm5
    addsd const_eps(%rip), %xmm5
    movsd -48(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd $1.0, %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, -56(%rbp)
    
    movsd -32(%rbp), %xmm5
    addsd const_eps(%rip), %xmm5
    movsd -48(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd $1.0, %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, -64(%rbp)
    
    movsd -40(%rbp), %xmm5
    addsd const_eps(%rip), %xmm5
    movsd -48(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd $1.0, %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, -72(%rbp)
    
    movsd $0.1, %xmm5
    movsd -56(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -80(%rbp)
    
    movsd $0.6, %xmm5
    movsd -64(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -88(%rbp)
    
    movsd $0.3, %xmm5
    movsd -72(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -96(%rbp)
    
    movsd -80(%rbp), %xmm5
    addsd -88(%rbp), %xmm5
    addsd -96(%rbp), %xmm5
    
    movsd -80(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, -104(%rbp)
    
    movsd -88(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, -112(%rbp)
    
    movsd -96(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, -120(%rbp)
    
    movsd $2.0, %xmm5
    mulsd %xmm0, %xmm5
    movsd $7.0, %xmm6
    mulsd %xmm1, %xmm6
    subsd %xmm6, %xmm5
    movsd $11.0, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd const_1_6(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd -104(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -128(%rbp)
    
    xorpd %xmm5, %xmm5
    subsd %xmm1, %xmm5
    movsd $5.0, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd $2.0, %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    movsd const_1_6(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd -112(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd -128(%rbp), %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, -128(%rbp)
    
    movsd $2.0, %xmm5
    mulsd %xmm2, %xmm5
    movsd $5.0, %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm4, %xmm5
    movsd const_1_6(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd -120(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd -128(%rbp), %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, -128(%rbp)
    
    movsd -128(%rbp), %xmm5
    mulsd %xmm14, %xmm5
    movsd $1.0, %xmm6
    subsd %xmm14, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -136(%rbp)
    
    movsd $0.3, %xmm5
    movsd -56(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -80(%rbp)
    
    movsd $0.6, %xmm5
    movsd -64(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -88(%rbp)
    
    movsd $0.1, %xmm5
    movsd -72(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -96(%rbp)
    
    movsd -80(%rbp), %xmm5
    addsd -88(%rbp), %xmm5
    addsd -96(%rbp), %xmm5
    
    movsd -80(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, -104(%rbp)
    
    movsd -88(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, -112(%rbp)
    
    movsd -96(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, -120(%rbp)
    
    xorpd %xmm5, %xmm5
    subsd %xmm0, %xmm5
    movsd $5.0, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm6, %xmm5
    movsd $2.0, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd const_1_6(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd -104(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -128(%rbp)
    
    movsd $2.0, %xmm5
    mulsd %xmm1, %xmm5
    movsd $5.0, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm3, %xmm5
    movsd const_1_6(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd -112(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd -128(%rbp), %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, -128(%rbp)
    
    movsd $11.0, %xmm5
    mulsd %xmm2, %xmm5
    movsd $7.0, %xmm6
    mulsd %xmm3, %xmm6
    subsd %xmm6, %xmm5
    movsd $2.0, %xmm6
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm5
    movsd const_1_6(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd -120(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd -128(%rbp), %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, -128(%rbp)
    
    movsd -128(%rbp), %xmm5
    mulsd %xmm14, %xmm5
    movsd $1.0, %xmm6
    subsd %xmm14, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -144(%rbp)
    
    movsd -136(%rbp), %xmm5
    movsd %xmm2, %xmm6
    subsd %xmm5, %xmm6
    movsd %xmm2, %xmm7
    movsd -144(%rbp), %xmm8
    subsd %xmm8, %xmm7
    mulsd %xmm7, %xmm6
    
    xorpd %xmm7, %xmm7
    cmpsd $2, %xmm6, %xmm7
    
    movsd %xmm2, %xmm8
    movsd -136(%rbp), %xmm9
    
    pxor %xmm10, %xmm10
    pcmpeqq %xmm7, %xmm10
    
    movsd %xmm8, %xmm11
    movsd %xmm9, %xmm12
    
    cmpsd $2, %xmm6, %xmm13
    movmskpd %xmm13, %eax
    
    test %eax, %eax
    jz .no_clip
    
    movsd %xmm2, -136(%rbp)
    movsd %xmm2, -144(%rbp)
    
.no_clip:
    mov %r11, %rax
    imul $7, %rax
    add %r10, %rax
    
    movsd -136(%rbp), %xmm5
    movsd %xmm5, (%r9,%rax,8)
    
    movsd -144(%rbp), %xmm5
    mov 16(%rbp), %rbx
    movsd %xmm5, (%rbx,%rax,8)
    
    inc %r10
    jmp .loop_v
    
.next_i:
    mov %r11, %rax
    imul $7, %rax
    
    mov 16(%rbp), %rbx
    
    movsd (%r15,%rax,8), %xmm5
    movsd -8(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, (%r15,%rax,8)
    
    movsd (%rbx,%rax,8), %xmm5
    movsd -8(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, (%rbx,%rax,8)
    
    mov %rax, %rcx
    add $32, %rcx
    
    movsd (%r15,%rcx,8), %xmm5
    movsd -16(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, (%r15,%rcx,8)
    
    movsd (%rbx,%rcx,8), %xmm5
    movsd -16(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, (%rbx,%rcx,8)
    
    inc %r11
    jmp .loop_i
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret
