.section .text
.globl spark_riemann

spark_riemann:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $256, %rsp
    
    mov 16(%rbp), %r10
    
    mov %r9, %rax
    mov %rax, -8(%rbp)
    movsd -8(%rbp), %xmm14
    
    movsd .L0p5(%rip), %xmm15
    
    xor %r11, %r11
    
.Lface_loop:
    cmp %r11, %rdi
    jge .Lexit
    
    mov %r11, %rax
    imul $7, %rax
    lea (%rdx,%rax,8), %r12
    
    movsd (%r12), %xmm0
    movsd 8(%r12), %xmm1
    movsd 16(%r12), %xmm2
    movsd 24(%r12), %xmm3
    movsd 32(%r12), %xmm4
    movsd 40(%r12), %xmm5
    movsd 48(%r12), %xmm6
    
    movsd %xmm0, -80(%rbp)
    movsd %xmm1, -72(%rbp)
    movsd %xmm2, -64(%rbp)
    movsd %xmm3, -56(%rbp)
    movsd %xmm4, -48(%rbp)
    movsd %xmm5, -40(%rbp)
    movsd %xmm6, -32(%rbp)
    
    mov %r11, %rax
    add $1, %rax
    imul $7, %rax
    lea (%rsi,%rax,8), %r13
    
    movsd (%r13), %xmm0
    movsd 8(%r13), %xmm1
    movsd 16(%r13), %xmm2
    movsd 24(%r13), %xmm3
    movsd 32(%r13), %xmm4
    movsd 40(%r13), %xmm5
    movsd 48(%r13), %xmm6
    
    movsd %xmm0, -24(%rbp)
    movsd %xmm1, -16(%rbp)
    movsd %xmm2, -120(%rbp)
    movsd %xmm3, -112(%rbp)
    movsd %xmm4, 8(%rbp)
    movsd %xmm5, 16(%rbp)
    movsd %xmm6, 24(%rbp)
    
    movsd -80(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    movsd -48(%rbp), %xmm2
    movsd 8(%rbp), %xmm3
    
    xorpd %xmm4, %xmm4
    
    comisd %xmm4, %xmm0
    jbe .Lzero_flux
    comisd %xmm14, %xmm0
    jb .Lzero_flux
    comisd %xmm4, %xmm1
    jbe .Lzero_flux
    comisd %xmm14, %xmm1
    jb .Lzero_flux
    comisd %xmm4, %xmm2
    jbe .Lzero_flux
    comisd %xmm14, %xmm2
    jb .Lzero_flux
    comisd %xmm4, %xmm3
    jbe .Lzero_flux
    comisd %xmm14, %xmm3
    jb .Lzero_flux
    
    movsd -40(%rbp), %xmm0
    movsd -48(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -80(%rbp), %xmm1
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -136(%rbp)
    
    movsd 16(%rbp), %xmm0
    movsd 8(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -24(%rbp), %xmm1
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -128(%rbp)
    
    movsd -72(%rbp), %xmm0
    movsd -136(%rbp), %xmm1
    subsd %xmm1, %xmm0
    
    movsd -16(%rbp), %xmm2
    movsd -128(%rbp), %xmm3
    subsd %xmm3, %xmm2
    
    comisd %xmm2, %xmm0
    jbe .Lsl_ok
    movsd %xmm2, %xmm0
.Lsl_ok:
    movsd %xmm0, %xmm10
    
    movsd -72(%rbp), %xmm0
    movsd -136(%rbp), %xmm1
    addsd %xmm1, %xmm0
    
    movsd -16(%rbp), %xmm2
    movsd -128(%rbp), %xmm3
    addsd %xmm3, %xmm2
    
    comisd %xmm0, %xmm2
    jae .Lsr_ok
    movsd %xmm0, %xmm2
.Lsr_ok:
    movsd %xmm2, %xmm11
    
    test %r8, %r8
    jz .Luse_hllc
    
    mov %r11, %rax
    mov (%rcx,%rax,8), %rax
    test %rax, %rax
    jnz .Luse_hlle
    
    mov %r11, %rax
    add $1, %rax
    mov (%rcx,%rax,8), %rax
    test %rax, %rax
    jz .Luse_hllc
    
.Luse_hlle:
    call .Lcompute_fluxes
    
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm10
    ja .Lhlle_left
    
    comisd %xmm0, %xmm11
    jb .Lhlle_right
    
    mov %r11, %rax
    imul $5, %rax
    lea (%r10,%rax,8), %r14
    
    movsd %xmm11, %xmm0
    movsd %xmm10, %xmm1
    subsd %xmm1, %xmm0
    
    movsd %xmm11, %xmm1
    movsd -240(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    
    movsd %xmm10, %xmm2
    movsd -200(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    
    subsd %xmm2, %xmm1
    
    movsd %xmm11, %xmm2
    movsd %xmm10, %xmm3
    mulsd %xmm3, %xmm2
    movsd -24(%rbp), %xmm3
    movsd -80(%rbp), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm3, %xmm2
    
    addsd %xmm2, %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, (%r14)
    
    movsd %xmm11, %xmm1
    movsd -232(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm10, %xmm2
    movsd -192(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm11, %xmm2
    movsd %xmm10, %xmm3
    mulsd %xmm3, %xmm2
    movsd -24(%rbp), %xmm3
    movsd -16(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    movsd -80(%rbp), %xmm4
    movsd -72(%rbp), %xmm5
    mulsd %xmm5, %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm0, %xmm2
    movsd %xmm11, %xmm3
    movsd %xmm10, %xmm4
    subsd %xmm4, %xmm3
    divsd %xmm3, %xmm1
    movsd %xmm1, 8(%r14)
    
    movsd %xmm11, %xmm1
    movsd -224(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm10, %xmm2
    movsd -184(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm11, %xmm2
    movsd %xmm10, %xmm3
    mulsd %xmm3, %xmm2
    movsd -24(%rbp), %xmm3
    movsd -120(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    movsd -80(%rbp), %xmm4
    movsd -64(%rbp), %xmm5
    mulsd %xmm5, %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm0, %xmm2
    movsd %xmm11, %xmm3
    movsd %xmm10, %xmm4
    subsd %xmm4, %xmm3
    divsd %xmm3, %xmm1
    movsd %xmm1, 16(%r14)
    
    movsd %xmm11, %xmm1
    movsd -216(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm10, %xmm2
    movsd -176(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm11, %xmm2
    movsd %xmm10, %xmm3
    mulsd %xmm3, %xmm2
    movsd -24(%rbp), %xmm3
    movsd -112(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    movsd -80(%rbp), %xmm4
    movsd -56(%rbp), %xmm5
    mulsd %xmm5, %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm0, %xmm2
    movsd %xmm11, %xmm3
    movsd %xmm10, %xmm4
    subsd %xmm4, %xmm3
    divsd %xmm3, %xmm1
    movsd %xmm1, 24(%r14)
    
    movsd %xmm11, %xmm1
    movsd -208(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm10, %xmm2
    movsd -168(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm11, %xmm2
    movsd %xmm10, %xmm3
    mulsd %xmm3, %xmm2
    movsd -160(%rbp), %xmm3
    movsd -144(%rbp), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm0, %xmm2
    movsd %xmm11, %xmm3
    movsd %xmm10, %xmm4
    subsd %xmm4, %xmm3
    divsd %xmm3, %xmm1
    movsd %xmm1, 32(%r14)
    jmp .Lnext_face
    
.Lhlle_left:
    mov %r11, %rax
    imul $5, %rax
    lea (%r10,%rax,8), %r14
    movsd -240(%rbp), %xmm0
    movsd %xmm0, (%r14)
    movsd -232(%rbp), %xmm0
    movsd %xmm0, 8(%r14)
    movsd -224(%rbp), %xmm0
    movsd %xmm0, 16(%r14)
    movsd -216(%rbp), %xmm0
    movsd %xmm0, 24(%r14)
    movsd -208(%rbp), %xmm0
    movsd %xmm0, 32(%r14)
    jmp .Lnext_face
    
.Lhlle_right:
    mov %r11, %rax
    imul $5, %rax
    lea (%r10,%rax,8), %r14
    movsd -200(%rbp), %xmm0
    movsd %xmm0, (%r14)
    movsd -192(%rbp), %xmm0
    movsd %xmm0, 8(%r14)
    movsd -184(%rbp), %xmm0
    movsd %xmm0, 16(%r14)
    movsd -176(%rbp), %xmm0
    movsd %xmm0, 24(%r14)
    movsd -168(%rbp), %xmm0
    movsd %xmm0, 32(%r14)
    jmp .Lnext_face
    
.Luse_hllc:
    call .Lcompute_fluxes
    
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm10
    jae .Lhllc_left_flux
    
    movsd -24(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    movsd %xmm11, %xmm2
    subsd %xmm1, %xmm2
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3
    
    movsd -80(%rbp), %xmm0
    movsd -72(%rbp), %xmm1
    movsd %xmm10, %xmm2
    subsd %xmm1, %xmm2
    movsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    mulsd %xmm2, %xmm4
    
    subsd %xmm4, %xmm3
    movsd -48(%rbp), %xmm4
    addsd %xmm4, %xmm3
    movsd 8(%rbp), %xmm4
    subsd %xmm4, %xmm3
    
    movsd -24(%rbp), %xmm0
    movsd %xmm11, %xmm1
    movsd -16(%rbp), %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    
    movsd -80(%rbp), %xmm0
    movsd %xmm10, %xmm1
    movsd -72(%rbp), %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    
    subsd %xmm5, %xmm4
    divsd %xmm4, %xmm3
    movsd %xmm3, %xmm12
    
    movsd -80(%rbp), %xmm0
    movsd %xmm10, %xmm1
    movsd -72(%rbp), %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm12, %xmm3
    subsd %xmm2, %xmm3
    mulsd %xmm1, %xmm0
    mulsd %xmm3, %xmm0
    movsd -48(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, %xmm13
    
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm12
    jae .Lhllc_use_left
    
    comisd %xmm0, %xmm11
    jae .Lhllc_use_right
    
    mov %r11, %rax
    imul $5, %rax
    lea (%r10,%rax,8), %r14
    movsd -200(%rbp), %xmm0
    movsd %xmm0, (%r14)
    movsd -192(%rbp), %xmm0
    movsd %xmm0, 8(%r14)
    movsd -184(%rbp), %xmm0
    movsd %xmm0, 16(%r14)
    movsd -176(%rbp), %xmm0
    movsd %xmm0, 24(%r14)
    movsd -168(%rbp), %xmm0
    movsd %xmm0, 32(%r14)
    jmp .Lnext_face
    
.Lhllc_use_left:
    mov %r11, %rax
    imul $5, %rax
    lea (%r10,%rax,8), %r14
    
    movsd -80(%rbp), %xmm0
    movsd -72(%rbp), %xmm1
    movsd -64(%rbp), %xmm2
    movsd -56(%rbp), %xmm3
    movsd -48(%rbp), %xmm4
    movsd -32(%rbp), %xmm5
    
    movsd %xmm10, %xmm6
    subsd %xmm1, %xmm6
    movsd %xmm10, %xmm7
    subsd %xmm12, %xmm7
    divsd %xmm7, %xmm6
    
    movsd %xmm1, %xmm7
    mulsd %xmm7, %xmm7
    movsd %xmm2, %xmm8
    mulsd %xmm8, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm3, %xmm8
    mulsd %xmm8, %xmm8
    addsd %xmm8, %xmm7
    mulsd %xmm15, %xmm7
    mulsd %xmm0, %xmm7
    addsd %xmm5, %xmm7
    
    movsd %xmm0, %xmm8
    mulsd %xmm6, %xmm8
    
    movsd -240(%rbp), %xmm9
    movsd %xmm8, %xmm0
    movsd -80(%rbp), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm10, %xmm0
    addsd %xmm9, %xmm0
    movsd %xmm0, (%r14)
    
    movsd -232(%rbp), %xmm9
    movsd %xmm8, %xmm0
    mulsd %xmm12, %xmm0
    movsd %xmm8, %xmm1
    movsd -72(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm10, %xmm0
    addsd %xmm9, %xmm0
    movsd %xmm0, 8(%r14)
    
    movsd -224(%rbp), %xmm9
    movsd %xmm8, %xmm0
    movsd -64(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm8, %xmm1
    mulsd -64(%rbp), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm10, %xmm0
    addsd %xmm9, %xmm0
    movsd %xmm0, 16(%r14)
    
    movsd -216(%rbp), %xmm9
    movsd %xmm8, %xmm0
    movsd -56(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm8, %xmm1
    mulsd -56(%rbp), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm10, %xmm0
    addsd %xmm9, %xmm0
    movsd %xmm0, 24(%r14)
    
    movsd -208(%rbp), %xmm9
    movsd %xmm7, %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm13, %xmm1
    movsd %xmm12, %xmm2
    mulsd %xmm2, %xmm1
    movsd -72(%rbp), %xmm2
    movsd -48(%rbp), %xmm3
    mulsd %xmm2, %xmm3
    subsd %xmm3, %xmm1
    movsd %xmm10, %xmm2
    subsd %xmm12, %xmm2
    divsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    subsd %xmm7, %xmm0
    mulsd %xmm10, %xmm0
    addsd %xmm9, %xmm0
    movsd %xmm0, 32(%r14)
    jmp .Lnext_face
    
.Lhllc_use_right:
    mov %r11, %rax
    imul $5, %rax
    lea (%r10,%rax,8), %r14
    
    movsd -24(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    movsd -120(%rbp), %xmm2
    movsd -112(%rbp), %xmm3
    movsd 8(%rbp), %xmm4
    movsd 24(%rbp), %xmm5
    
    movsd %xmm11, %xmm6
    subsd %xmm1, %xmm6
    movsd %xmm11, %xmm7
    subsd %xmm12, %xmm7
    divsd %xmm7, %xmm6
    
    movsd %xmm1, %xmm7
    mulsd %xmm7, %xmm7
    movsd %xmm2, %xmm8
    mulsd %xmm8, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm3, %xmm8
    mulsd %xmm8, %xmm8
    addsd %xmm8, %xmm7
    mulsd %xmm15, %xmm7
    mulsd %xmm0, %xmm7
    addsd %xmm5, %xmm7
    
    movsd %xmm0, %xmm8
    mulsd %xmm6, %xmm8
    
    movsd -200(%rbp), %xmm9
    movsd %xmm8, %xmm0
    movsd -24(%rbp), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm11, %xmm0
    addsd %xmm9, %xmm0
    movsd %xmm0, (%r14)
    
    movsd -192(%rbp), %xmm9
    movsd %xmm8, %xmm0
    mulsd %xmm12, %xmm0
    movsd %xmm8, %xmm1
    movsd -16(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm11, %xmm0
    addsd %xmm9, %xmm0
    movsd %xmm0, 8(%r14)
    
    movsd -184(%rbp), %xmm9
    movsd %xmm8, %xmm0
    movsd -120(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm8, %xmm1
    mulsd -120(%rbp), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm11, %xmm0
    addsd %xmm9, %xmm0
    movsd %xmm0, 16(%r14)
    
    movsd -176(%rbp), %xmm9
    movsd %xmm8, %xmm0
    movsd -112(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm8, %xmm1
    mulsd -112(%rbp), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm11, %xmm0
    addsd %xmm9, %xmm0
    movsd %xmm0, 24(%r14)
    
    movsd -168(%rbp), %xmm9
    movsd %xmm7, %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm13, %xmm1
    movsd %xmm12, %xmm2
    mulsd %xmm2, %xmm1
    movsd -16(%rbp), %xmm2
    movsd 8(%rbp), %xmm3
    mulsd %xmm2, %xmm3
    subsd %xmm3, %xmm1
    movsd %xmm11, %xmm2
    subsd %xmm12, %xmm2
    divsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    subsd %xmm7, %xmm0
    mulsd %xmm11, %xmm0
    addsd %xmm9, %xmm0
    movsd %xmm0, 32(%r14)
    jmp .Lnext_face
    
.Lhllc_left_flux:
    mov %r11, %rax
    imul $5, %rax
    lea (%r10,%rax,8), %r14
    movsd -240(%rbp), %xmm0
    movsd %xmm0, (%r14)
    movsd -232(%rbp), %xmm0
    movsd %xmm0, 8(%r14)
    movsd -224(%rbp), %xmm0
    movsd %xmm0, 16(%r14)
    movsd -216(%rbp), %xmm0
    movsd %xmm0, 24(%r14)
    movsd -208(%rbp), %xmm0
    movsd %xmm0, 32(%r14)
    jmp .Lnext_face
    
.Lzero_flux:
    mov %r11, %rax
    imul $5, %rax
    lea (%r10,%rax,8), %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    
.Lnext_face:
    inc %r11
    jmp .Lface_loop
    
.Lexit:
    add $256, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.Lcompute_fluxes:
    movsd -80(%rbp), %xmm0
    movsd -72(%rbp), %xmm1
    movsd -64(%rbp), %xmm2
    movsd -56(%rbp), %xmm3
    movsd -48(%rbp), %xmm4
    movsd -32(%rbp), %xmm5
    
    movsd %xmm1, %xmm6
    mulsd %xmm6, %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm15, %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm6, -160(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -240(%rbp)
    
    movsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, -232(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, -224(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, -216(%rbp)
    
    movsd -160(%rbp), %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -208(%rbp)
    
    movsd -24(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    movsd -120(%rbp), %xmm2
    movsd -112(%rbp), %xmm3
    movsd 8(%rbp), %xmm4
    movsd 24(%rbp), %xmm5
    
    movsd %xmm1, %xmm6
    mulsd %xmm6, %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm15, %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm6, -144(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -200(%rbp)
    
    movsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, -192(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, -184(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, -176(%rbp)
    
    movsd -144(%rbp), %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -168(%rbp)
    
    ret

.section .data
.L0p5:
    .double 0.5
