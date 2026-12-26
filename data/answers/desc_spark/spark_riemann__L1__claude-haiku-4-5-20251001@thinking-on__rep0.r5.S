.section .rodata
.align 8
.L0p5: .double 0.5

.text
.globl spark_riemann

spark_riemann:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $0x300, %rsp
    
    mov %rdi, %r12      # n
    mov %rsi, %r13      # qm
    mov %rdx, %r14      # qp
    mov %rcx, %rbx      # shock
    mov %r8, %r10       # hybrid
    mov %r9, %r11       # flux
    movsd %xmm0, (%rsp) # tiny
    
    lea .L0p5(%rip), %rax
    movsd (%rax), %xmm15
    
    xor %r15d, %r15d
.Lface_loop:
    cmp %r12, %r15
    ja .Lface_loop_end
    
    mov %r15, %rax
    imul $56, %rax
    
    movsd (%r14,%rax), %xmm0
    movsd %xmm0, 8(%rsp)
    movsd 8(%r14,%rax), %xmm0
    movsd %xmm0, 16(%rsp)
    movsd 16(%r14,%rax), %xmm0
    movsd %xmm0, 24(%rsp)
    movsd 24(%r14,%rax), %xmm0
    movsd %xmm0, 32(%rsp)
    movsd 32(%r14,%rax), %xmm0
    movsd %xmm0, 40(%rsp)
    movsd 40(%r14,%rax), %xmm0
    movsd %xmm0, 48(%rsp)
    movsd 48(%r14,%rax), %xmm0
    movsd %xmm0, 56(%rsp)
    
    mov %r15, %rax
    add $1, %rax
    imul $56, %rax
    
    movsd (%r13,%rax), %xmm0
    movsd %xmm0, 64(%rsp)
    movsd 8(%r13,%rax), %xmm0
    movsd %xmm0, 72(%rsp)
    movsd 16(%r13,%rax), %xmm0
    movsd %xmm0, 80(%rsp)
    movsd 24(%r13,%rax), %xmm0
    movsd %xmm0, 88(%rsp)
    movsd 32(%r13,%rax), %xmm0
    movsd %xmm0, 96(%rsp)
    movsd 40(%r13,%rax), %xmm0
    movsd %xmm0, 104(%rsp)
    movsd 48(%r13,%rax), %xmm0
    movsd %xmm0, 112(%rsp)
    
    movsd (%rsp), %xmm7
    
    movsd 8(%rsp), %xmm0
    cmpltsd %xmm7, %xmm0
    movq %xmm0, %rax
    test %rax, %rax
    jnz .Lzero_flux
    
    movsd 64(%rsp), %xmm0
    cmpltsd %xmm7, %xmm0
    movq %xmm0, %rax
    test %rax, %rax
    jnz .Lzero_flux
    
    movsd 40(%rsp), %xmm0
    cmpltsd %xmm7, %xmm0
    movq %xmm0, %rax
    test %rax, %rax
    jnz .Lzero_flux
    
    movsd 96(%rsp), %xmm0
    cmpltsd %xmm7, %xmm0
    movq %xmm0, %rax
    test %rax, %rax
    jnz .Lzero_flux
    
    movsd 48(%rsp), %xmm0
    mulsd 40(%rsp), %xmm0
    divsd 8(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 120(%rsp)
    
    movsd 104(%rsp), %xmm0
    mulsd 96(%rsp), %xmm0
    divsd 64(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 128(%rsp)
    
    movsd 16(%rsp), %xmm0
    subsd 120(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    subsd 128(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, 136(%rsp)
    
    movsd 16(%rsp), %xmm0
    addsd 120(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    addsd 128(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 144(%rsp)
    
    movsd 16(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 24(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 32(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 8(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 56(%rsp), %xmm0
    movsd %xmm0, 152(%rsp)
    
    movsd 72(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 80(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 88(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 64(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 112(%rsp), %xmm0
    movsd %xmm0, 160(%rsp)
    
    movsd 8(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    movsd %xmm0, 168(%rsp)
    
    movsd 16(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    mulsd 8(%rsp), %xmm0
    addsd 40(%rsp), %xmm0
    movsd %xmm0, 176(%rsp)
    
    movsd 8(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    movsd %xmm0, 184(%rsp)
    
    movsd 8(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0
    movsd %xmm0, 192(%rsp)
    
    movsd 152(%rsp), %xmm0
    addsd 40(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    movsd %xmm0, 200(%rsp)
    
    movsd 64(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    movsd %xmm0, 208(%rsp)
    
    movsd 72(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    mulsd 64(%rsp), %xmm0
    addsd 96(%rsp), %xmm0
    movsd %xmm0, 216(%rsp)
    
    movsd 64(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    movsd %xmm0, 224(%rsp)
    
    movsd 64(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    mulsd 88(%rsp), %xmm0
    movsd %xmm0, 232(%rsp)
    
    movsd 160(%rsp), %xmm0
    addsd 96(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    movsd %xmm0, 240(%rsp)
    
    cmp $0, %r10
    je .Lhllc_scheme
    
    mov %r15, %rax
    mov (%rbx,%rax,8), %rcx
    mov %r15, %rax
    add $1, %rax
    mov (%rbx,%rax,8), %rdx
    or %rcx, %rdx
    je .Lhllc_scheme
    
    movsd 136(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    cmpltsd %xmm0, %xmm1
    movq %xmm1, %rax
    test %rax, %rax
    jnz .Lhlle_use_fl
    
    movsd 144(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    cmpltsd %xmm0, %xmm1
    movq %xmm1, %rax
    test %rax, %rax
    jnz .Lhlle_use_fr
    
    jmp .Lhlle_middle
    
.Lhlle_use_fl:
    mov %r15, %rax
    imul $40, %rax
    movsd 168(%rsp), %xmm0
    movsd %xmm0, (%r11,%rax)
    movsd 176(%rsp), %xmm0
    movsd %xmm0, 8(%r11,%rax)
    movsd 184(%rsp), %xmm0
    movsd %xmm0, 16(%r11,%rax)
    movsd 192(%rsp), %xmm0
    movsd %xmm0, 24(%r11,%rax)
    movsd 200(%rsp), %xmm0
    movsd %xmm0, 32(%r11,%rax)
    jmp .Lnext_face
    
.Lhlle_use_fr:
    mov %r15, %rax
    imul $40, %rax
    movsd 208(%rsp), %xmm0
    movsd %xmm0, (%r11,%rax)
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 8(%r11,%rax)
    movsd 224(%rsp), %xmm0
    movsd %xmm0, 16(%r11,%rax)
    movsd 232(%rsp), %xmm0
    movsd %xmm0, 24(%r11,%rax)
    movsd 240(%rsp), %xmm0
    movsd %xmm0, 32(%r11,%rax)
    jmp .Lnext_face
    
.Lhlle_middle:
    movsd 144(%rsp), %xmm8
    movsd 136(%rsp), %xmm9
    subsd %xmm9, %xmm8
    
    mov %r15, %rax
    imul $40, %rax
    
    movsd 168(%rsp), %xmm0
    mulsd 144(%rsp), %xmm0
    movsd 208(%rsp), %xmm1
    mulsd 136(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 144(%rsp), %xmm1
    mulsd 136(%rsp), %xmm1
    movsd 64(%rsp), %xmm2
    subsd 8(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm8, %xmm0
    movsd %xmm0, (%r11,%rax)
    
    movsd 176(%rsp), %xmm0
    mulsd 144(%rsp), %xmm0
    movsd 216(%rsp), %xmm1
    mulsd 136(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 144(%rsp), %xmm1
    mulsd 136(%rsp), %xmm1
    movsd 72(%rsp), %xmm2
    mulsd 64(%rsp), %xmm2
    movsd 16(%rsp), %xmm3
    mulsd 8(%rsp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm8, %xmm0
    movsd %xmm0, 8(%r11,%rax)
    
    movsd 184(%rsp), %xmm0
    mulsd 144(%rsp), %xmm0
    movsd 224(%rsp), %xmm1
    mulsd 136(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 144(%rsp), %xmm1
    mulsd 136(%rsp), %xmm1
    movsd 80(%rsp), %xmm2
    mulsd 64(%rsp), %xmm2
    movsd 24(%rsp), %xmm3
    mulsd 8(%rsp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm8, %xmm0
    movsd %xmm0, 16(%r11,%rax)
    
    movsd 192(%rsp), %xmm0
    mulsd 144(%rsp), %xmm0
    movsd 232(%rsp), %xmm1
    mulsd 136(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 144(%rsp), %xmm1
    mulsd 136(%rsp), %xmm1
    movsd 88(%rsp), %xmm2
    mulsd 64(%rsp), %xmm2
    movsd 32(%rsp), %xmm3
    mulsd 8(%rsp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm8, %xmm0
    movsd %xmm0, 24(%r11,%rax)
    
    movsd 200(%rsp), %xmm0
    mulsd 144(%rsp), %xmm0
    movsd 240(%rsp), %xmm1
    mulsd 136(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 144(%rsp), %xmm1
    mulsd 136(%rsp), %xmm1
    movsd 160(%rsp), %xmm2
    subsd 152(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm8, %xmm0
    movsd %xmm0, 32(%r11,%rax)
    jmp .Lnext_face
    
.Lhllc_scheme:
    movsd 136(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    cmpltsd %xmm1, %xmm0
    movq %xmm0, %rax
    test %rax, %rax
    jz .Lhllc_use_fl
    
    movsd 64(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    movsd 144(%rsp), %xmm2
    subsd %xmm1, %xmm2
    movsd %xmm2, %xmm3
    mulsd %xmm1, %xmm3
    mulsd %xmm0, %xmm3
    
    movsd 8(%rsp), %xmm0
    movsd 16(%rsp), %xmm1
    movsd 136(%rsp), %xmm2
    subsd %xmm1, %xmm2
    movsd %xmm2, %xmm4
    mulsd %xmm1, %xmm4
    mulsd %xmm0, %xmm4
    
    subsd %xmm4, %xmm3
    movsd 40(%rsp), %xmm4
    subsd 96(%rsp), %xmm4
    addsd %xmm4, %xmm3
    
    movsd 64(%rsp), %xmm0
    movsd 144(%rsp), %xmm1
    subsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 8(%rsp), %xmm1
    movsd 136(%rsp), %xmm2
    subsd 16(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    
    divsd %xmm0, %xmm3
    movsd %xmm3, 248(%rsp)
    
    movsd 8(%rsp), %xmm0
    movsd 136(%rsp), %xmm1
    subsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 248(%rsp), %xmm1
    subsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    addsd 40(%rsp), %xmm0
    movsd %xmm0, 256(%rsp)
    
    movsd 248(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    cmpltsd %xmm1, %xmm0
    movq %xmm0, %rax
    test %rax, %rax
    jnz .Lhllc_use_l
    
    movsd 144(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    cmpltsd %xmm1, %xmm0
    movq %xmm0, %rax
    test %rax, %rax
    jnz .Lhllc_use_r
    
    mov %r15, %rax
    imul $40, %rax
    movsd 208(%rsp), %xmm0
    movsd %xmm0, (%r11,%rax)
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 8(%r11,%rax)
    movsd 224(%rsp), %xmm0
    movsd %xmm0, 16(%r11,%rax)
    movsd 232(%rsp), %xmm0
    movsd %xmm0, 24(%r11,%rax)
    movsd 240(%rsp), %xmm0
    movsd %xmm0, 32(%r11,%rax)
    jmp .Lnext_face
    
.Lhllc_use_fl:
    mov %r15, %rax
    imul $40, %rax
    movsd 168(%rsp), %xmm0
    movsd %xmm0, (%r11,%rax)
    movsd 176(%rsp), %xmm0
    movsd %xmm0, 8(%r11,%rax)
    movsd 184(%rsp), %xmm0
    movsd %xmm0, 16(%r11,%rax)
    movsd 192(%rsp), %xmm0
    movsd %xmm0, 24(%r11,%rax)
    movsd 200(%rsp), %xmm0
    movsd %xmm0, 32(%r11,%rax)
    jmp .Lnext_face
    
.Lhllc_use_l:
    mov %r15, %rax
    imul $40, %rax
    
    movsd 136(%rsp), %xmm10
    subsd 248(%rsp), %xmm10
    
    movsd 136(%rsp), %xmm0
    subsd 16(%rsp), %xmm0
    movsd 8(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    divsd %xmm10, %xmm1
    
    movsd 168(%rsp), %xmm2
    movsd %xmm1, %xmm3
    subsd 8(%rsp), %xmm3
    mulsd 136(%rsp), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r11,%rax)
    
    movsd %xmm1, %xmm2
    mulsd 248(%rsp), %xmm2
    
    movsd 176(%rsp), %xmm3
    movsd 8(%rsp), %xmm4
    mulsd 16(%rsp), %xmm4
    movsd %xmm2, %xmm5
    subsd %xmm4, %xmm5
    mulsd 136(%rsp), %xmm5
    addsd %xmm5, %xmm3
    movsd %xmm3, 8(%r11,%rax)
    
    movsd 136(%rsp), %xmm0
    subsd 16(%rsp), %xmm0
    movsd 8(%rsp), %xmm2
    mulsd 24(%rsp), %xmm2
    mulsd %xmm0, %xmm2
    divsd %xmm10, %xmm2
    
    movsd 184(%rsp), %xmm3
    movsd 8(%rsp), %xmm4
    mulsd 24(%rsp), %xmm4
    movsd %xmm2, %xmm5
    subsd %xmm4, %xmm5
    mulsd 136(%rsp), %xmm5
    addsd %xmm5, %xmm3
    movsd %xmm3, 16(%r11,%rax)
    
    movsd 136(%rsp), %xmm0
    subsd 16(%rsp), %xmm0
    movsd 8(%rsp), %xmm2
    mulsd 32(%rsp), %xmm2
    mulsd %xmm0, %xmm2
    divsd %xmm10, %xmm2
    
    movsd 192(%rsp), %xmm3
    movsd 8(%rsp), %xmm4
    mulsd 32(%rsp), %xmm4
    movsd %xmm2, %xmm5
    subsd %xmm4, %xmm5
    mulsd 136(%rsp), %xmm5
    addsd %xmm5, %xmm3
    movsd %xmm3, 24(%r11,%rax)
    
    movsd 136(%rsp), %xmm0
    subsd 16(%rsp), %xmm0
    movsd 152(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    divsd %xmm10, %xmm1
    
    movsd 256(%rsp), %xmm2
    movsd 248(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    movsd 40(%rsp), %xmm3
    mulsd 16(%rsp), %xmm3
    subsd %xmm3, %xmm2
    divsd %xmm10, %xmm2
    
    addsd %xmm2, %xmm1
    
    movsd 200(%rsp), %xmm2
    movsd %xmm1, %xmm3
    subsd 152(%rsp), %xmm3
    mulsd 136(%rsp), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, 32(%r11,%rax)
    jmp .Lnext_face
    
.Lhllc_use_r:
    mov %r15, %rax
    imul $40, %rax
    
    movsd 144(%rsp), %xmm10
    subsd 248(%rsp), %xmm10
    
    movsd 144(%rsp), %xmm0
    subsd 72(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    divsd %xmm10, %xmm1
    
    movsd 208(%rsp), %xmm2
    movsd %xmm1, %xmm3
    subsd 64(%rsp), %xmm3
    mulsd 144(%rsp), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r11,%rax)
    
    movsd %xmm1, %xmm2
    mulsd 248(%rsp), %xmm2
    
    movsd 216(%rsp), %xmm3
    movsd 64(%rsp), %xmm4
    mulsd 72(%rsp), %xmm4
    movsd %xmm2, %xmm5
    subsd %xmm4, %xmm5
    mulsd 144(%rsp), %xmm5
    addsd %xmm5, %xmm3
    movsd %xmm3, 8(%r11,%rax)
    
    movsd 144(%rsp), %xmm0
    subsd 72(%rsp), %xmm0
    movsd 64(%rsp), %xmm2
    mulsd 80(%rsp), %xmm2
    mulsd %xmm0, %xmm2
    divsd %xmm10, %xmm2
    
    movsd 224(%rsp), %xmm3
    movsd 64(%rsp), %xmm4
    mulsd 80(%rsp), %xmm4
    movsd %xmm2, %xmm5
    subsd %xmm4, %xmm5
    mulsd 144(%rsp), %xmm5
    addsd %xmm5, %xmm3
    movsd %xmm3, 16(%r11,%rax)
    
    movsd 144(%rsp), %xmm0
    subsd 72(%rsp), %xmm0
    movsd 64(%rsp), %xmm2
    mulsd 88(%rsp), %xmm2
    mulsd %xmm0, %xmm2
    divsd %xmm10, %xmm2
    
    movsd 232(%rsp), %xmm3
    movsd 64(%rsp), %xmm4
    mulsd 88(%rsp), %xmm4
    movsd %xmm2, %xmm5
    subsd %xmm4, %xmm5
    mulsd 144(%rsp), %xmm5
    addsd %xmm5, %xmm3
    movsd %xmm3, 24(%r11,%rax)
    
    movsd 144(%rsp), %xmm0
    subsd 72(%rsp), %xmm0
    movsd 160(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    divsd %xmm10, %xmm1
    
    movsd 256(%rsp), %xmm2
    movsd 248(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    movsd 96(%rsp), %xmm3
    mulsd 72(%rsp), %xmm3
    subsd %xmm3, %xmm2
    divsd %xmm10, %xmm2
    
    addsd %xmm2, %xmm1
    
    movsd 240(%rsp), %xmm2
    movsd %xmm1, %xmm3
    subsd 160(%rsp), %xmm3
    mulsd 144(%rsp), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, 32(%r11,%rax)
    jmp .Lnext_face
    
.Lzero_flux:
    xorpd %xmm0, %xmm0
    mov %r15, %rax
    imul $40, %rax
    movsd %xmm0, (%r11,%rax)
    movsd %xmm0, 8(%r11,%rax)
    movsd %xmm0, 16(%r11,%rax)
    movsd %xmm0, 24(%r11,%rax)
    movsd %xmm0, 32(%r11,%rax)
    
.Lnext_face:
    inc %r15
    jmp .Lface_loop
    
.Lface_loop_end:
    add $0x300, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
