.section .rodata
.align 8
half_val: .double 0.5

.text
.globl spark_riemann

spark_riemann:
    pushq %rbx
    subq $352, %rsp
    
    xorl %r10d, %r10d
    
.loop_faces:
    cmpq %rdi, %r10
    jg .done
    
    movq %r10, %rax
    imulq $56, %rax
    movq %r10, %r11
    incq %r11
    imulq $56, %r11
    
    movsd (%rdx, %rax), %xmm0
    movsd 8(%rdx, %rax), %xmm1
    movsd 16(%rdx, %rax), %xmm2
    movsd 24(%rdx, %rax), %xmm3
    movsd 32(%rdx, %rax), %xmm4
    movsd 40(%rdx, %rax), %xmm5
    movsd 48(%rdx, %rax), %xmm6
    
    movsd (%rsi, %r11), %xmm7
    movsd 8(%rsi, %r11), %xmm8
    movsd 16(%rsi, %r11), %xmm9
    movsd 24(%rsi, %r11), %xmm10
    movsd 32(%rsi, %r11), %xmm11
    movsd 40(%rsi, %r11), %xmm12
    movsd 48(%rsi, %r11), %xmm13
    
    xorpd %xmm15, %xmm15
    
    comisd %xmm15, %xmm0
    jbe .check_tiny_rL
    comisd %xmm0, %xmm4
    jbe .check_tiny_rR
    jmp .check_tiny_rR
.check_tiny_rL:
    comisd %xmm15, %xmm0
    ja .tiny_zero_flux
.check_tiny_rR:
    comisd %xmm15, %xmm7
    jbe .check_tiny_pL
    comisd %xmm7, %xmm11
    jbe .check_tiny_pL
    jmp .check_tiny_pL
.check_tiny_pL:
    comisd %xmm15, %xmm4
    jbe .check_tiny_pR
    comisd %xmm4, %xmm4
    jbe .check_tiny_pR
    jmp .check_tiny_pR
.check_tiny_pR:
    comisd %xmm15, %xmm11
    jbe .compute_cs
    comisd %xmm11, %xmm11
    jbe .compute_cs
    jmp .compute_cs
    
.tiny_zero_flux:
    movq %r10, %rax
    imulq $40, %rax
    xorpd %xmm15, %xmm15
    movsd %xmm15, (%r9, %rax)
    movsd %xmm15, 8(%r9, %rax)
    movsd %xmm15, 16(%r9, %rax)
    movsd %xmm15, 24(%r9, %rax)
    movsd %xmm15, 32(%r9, %rax)
    jmp .next_face
    
.compute_cs:
    movsd %xmm5, %xmm14
    mulsd %xmm4, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14
    movsd %xmm14, 256(%rsp)
    
    movsd %xmm12, %xmm14
    mulsd %xmm11, %xmm14
    divsd %xmm7, %xmm14
    sqrtsd %xmm14, %xmm14
    movsd %xmm14, 264(%rsp)
    
    movsd %xmm1, %xmm14
    subsd 256(%rsp), %xmm14
    movsd %xmm8, %xmm15
    subsd 264(%rsp), %xmm15
    comisd %xmm15, %xmm14
    jbe .sl_is_right
    movsd %xmm15, %xmm14
.sl_is_right:
    movsd %xmm14, 272(%rsp)
    
    movsd %xmm1, %xmm14
    addsd 256(%rsp), %xmm14
    movsd %xmm8, %xmm15
    addsd 264(%rsp), %xmm15
    comisd %xmm15, %xmm14
    jae .sr_is_left
    movsd %xmm15, %xmm14
.sr_is_left:
    movsd %xmm14, 280(%rsp)
    
    movsd %xmm1, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm2, %xmm15
    mulsd %xmm2, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm3, %xmm15
    mulsd %xmm3, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm14, (%rsp)
    
    movsd %xmm8, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm9, %xmm15
    mulsd %xmm9, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm10, %xmm15
    mulsd %xmm10, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm14, 8(%rsp)
    
    movsd %xmm0, 16(%rsp)
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, 24(%rsp)
    movsd %xmm0, %xmm14
    mulsd %xmm2, %xmm14
    movsd %xmm14, 32(%rsp)
    movsd %xmm0, %xmm14
    mulsd %xmm3, %xmm14
    movsd %xmm14, 40(%rsp)
    
    movsd (%rsp), %xmm14
    mulsd %xmm0, %xmm14
    movsd half_val(%rip), %xmm15
    mulsd %xmm15, %xmm14
    addsd %xmm6, %xmm14
    movsd %xmm14, 48(%rsp)
    
    movsd %xmm7, 56(%rsp)
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm14, 64(%rsp)
    movsd %xmm7, %xmm14
    mulsd %xmm9, %xmm14
    movsd %xmm14, 72(%rsp)
    movsd %xmm7, %xmm14
    mulsd %xmm10, %xmm14
    movsd %xmm14, 80(%rsp)
    
    movsd 8(%rsp), %xmm14
    mulsd %xmm7, %xmm14
    movsd half_val(%rip), %xmm15
    mulsd %xmm15, %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm14, 88(%rsp)
    
    movsd 24(%rsp), %xmm14
    movsd %xmm14, 96(%rsp)
    movsd 24(%rsp), %xmm14
    mulsd %xmm1, %xmm14
    addsd %xmm4, %xmm14
    movsd %xmm14, 104(%rsp)
    movsd 32(%rsp), %xmm14
    movsd %xmm14, 112(%rsp)
    movsd 40(%rsp), %xmm14
    movsd %xmm14, 120(%rsp)
    movsd 48(%rsp), %xmm14
    addsd %xmm4, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, 128(%rsp)
    
    movsd 64(%rsp), %xmm14
    movsd %xmm14, 136(%rsp)
    movsd 64(%rsp), %xmm14
    mulsd %xmm8, %xmm14
    addsd %xmm11, %xmm14
    movsd %xmm14, 144(%rsp)
    movsd 72(%rsp), %xmm14
    movsd %xmm14, 152(%rsp)
    movsd 80(%rsp), %xmm14
    movsd %xmm14, 160(%rsp)
    movsd 88(%rsp), %xmm14
    addsd %xmm11, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm14, 168(%rsp)
    
    testq %r8, %r8
    jz .standard_riemann
    
    movq (%rcx, %r10, 8), %rax
    orq 8(%rcx, %r10, 8), %rax
    testq %rax, %rax
    jz .standard_riemann
    
    movsd 272(%rsp), %xmm14
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm14
    jg .copy_fl
    
    movsd 280(%rsp), %xmm14
    comisd %xmm15, %xmm14
    jl .copy_fr
    
    movq %r10, %rax
    imulq $40, %rax
    movsd 280(%rsp), %xmm14
    subsd 272(%rsp), %xmm14
    movsd %xmm14, 176(%rsp)
    
    xorl %ebx, %ebx
.hybrid_loop:
    cmpq $5, %rbx
    jge .next_face
    
    movsd 96(%rsp, %rbx, 8), %xmm0
    movsd 136(%rsp, %rbx, 8), %xmm1
    movsd 16(%rsp, %rbx, 8), %xmm2
    movsd 56(%rsp, %rbx, 8), %xmm3
    
    movsd 280(%rsp), %xmm4
    mulsd %xmm0, %xmm4
    movsd 272(%rsp), %xmm5
    mulsd %xmm1, %xmm5
    subsd %xmm5, %xmm4
    movsd %xmm3, %xmm5
    subsd %xmm2, %xmm5
    movsd 280(%rsp), %xmm6
    mulsd 272(%rsp), %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm4
    divsd 176(%rsp), %xmm4
    movsd %xmm4, (%r9, %rax, 1)
    
    addq $8, %rax
    incq %rbx
    jmp .hybrid_loop
    
.copy_fl:
    movq %r10, %rax
    imulq $40, %rax
    xorl %ebx, %ebx
.copy_fl_loop:
    cmpq $5, %rbx
    jge .next_face
    movsd 96(%rsp, %rbx, 8), %xmm0
    movsd %xmm0, (%r9, %rax)
    addq $8, %rax
    incq %rbx
    jmp .copy_fl_loop
    
.copy_fr:
    movq %r10, %rax
    imulq $40, %rax
    xorl %ebx, %ebx
.copy_fr_loop:
    cmpq $5, %rbx
    jge .next_face
    movsd 136(%rsp, %rbx, 8), %xmm0
    movsd %xmm0, (%r9, %rax)
    addq $8, %rax
    incq %rbx
    jmp .copy_fr_loop
    
.standard_riemann:
    movsd 272(%rsp), %xmm14
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm14
    jge .use_fl
    
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    movsd 280(%rsp), %xmm12
    subsd %xmm8, %xmm12
    mulsd %xmm14, %xmm12
    
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    movsd 272(%rsp), %xmm13
    subsd %xmm1, %xmm13
    mulsd %xmm14, %xmm13
    
    subsd %xmm13, %xmm12
    addsd %xmm4, %xmm12
    subsd %xmm11, %xmm12
    
    movsd %xmm7, %xmm14
    movsd 280(%rsp), %xmm13
    subsd %xmm8, %xmm13
    mulsd %xmm14, %xmm13
    
    movsd %xmm0, %xmm14
    movsd 272(%rsp), %xmm15
    subsd %xmm1, %xmm15
    mulsd %xmm14, %xmm15
    
    subsd %xmm15, %xmm13
    divsd %xmm13, %xmm12
    movsd %xmm12, 184(%rsp)
    
    movsd 272(%rsp), %xmm14
    subsd %xmm1, %xmm14
    movsd %xmm14, 192(%rsp)
    
    movsd 272(%rsp), %xmm14
    subsd 184(%rsp), %xmm14
    movsd %xmm14, 200(%rsp)
    
    movsd 280(%rsp), %xmm14
    subsd %xmm8, %xmm14
    movsd %xmm14, 208(%rsp)
    
    movsd 280(%rsp), %xmm14
    subsd 184(%rsp), %xmm14
    movsd %xmm14, 216(%rsp)
    
    movsd %xmm0, %xmm14
    movsd 192(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    movsd 200(%rsp), %xmm13
    subsd %xmm1, %xmm13
    mulsd %xmm14, %xmm13
    addsd %xmm4, %xmm13
    movsd %xmm13, 224(%rsp)
    
    movsd 184(%rsp), %xmm14
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm14
    jge .riemann_left
    
    movsd 280(%rsp), %xmm14
    comisd %xmm15, %xmm14
    jge .riemann_right
    
    movq %r10, %rax
    imulq $40, %rax
    xorl %ebx, %ebx
.copy_fr_riemann:
    cmpq $5, %rbx
    jge .next_face
    movsd 136(%rsp, %rbx, 8), %xmm0
    movsd %xmm0, (%r9, %rax)
    addq $8, %rax
    incq %rbx
    jmp .copy_fr_riemann
    
.riemann_left:
    movsd 272(%rsp), %xmm12
    movsd %xmm12, 232(%rsp)
    
    movsd 16(%rsp), %xmm14
    movsd 192(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    divsd 200(%rsp), %xmm14
    movsd %xmm14, 240(%rsp)
    
    movsd 240(%rsp), %xmm14
    mulsd 184(%rsp), %xmm14
    movsd %xmm14, 248(%rsp)
    
    movsd 32(%rsp), %xmm14
    movsd 192(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    divsd 200(%rsp), %xmm14
    
    movsd %xmm14, 256(%rsp)
    
    movsd 40(%rsp), %xmm14
    movsd 192(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    divsd 200(%rsp), %xmm14
    movsd %xmm14, 264(%rsp)
    
    movsd 48(%rsp), %xmm14
    movsd 192(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    divsd 200(%rsp), %xmm14
    
    movsd 224(%rsp), %xmm15
    mulsd 184(%rsp), %xmm15
    movsd %xmm4, %xmm12
    mulsd %xmm1, %xmm12
    subsd %xmm12, %xmm15
    divsd 200(%rsp), %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm14, 272(%rsp)
    
    movq %r10, %rax
    imulq $40, %rax
    movsd 232(%rsp), %xmm12
    
    xorl %ebx, %ebx
.riemann_left_flux:
    cmpq $5, %rbx
    jge .next_face
    
    movsd 96(%rsp, %rbx, 8), %xmm0
    movsd 240(%rsp, %rbx, 8), %xmm1
    movsd 16(%rsp, %rbx, 8), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm12, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r9, %rax)
    addq $8, %rax
    incq %rbx
    jmp .riemann_left_flux
    
.riemann_right:
    movsd 280(%rsp), %xmm12
    movsd %xmm12, 232(%rsp)
    
    movsd 56(%rsp), %xmm14
    movsd 208(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    divsd 216(%rsp), %xmm14
    movsd %xmm14, 240(%rsp)
    
    movsd 240(%rsp), %xmm14
    mulsd 184(%rsp), %xmm14
    movsd %xmm14, 248(%rsp)
    
    movsd 72(%rsp), %xmm14
    movsd 208(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    divsd 216(%rsp), %xmm14
    movsd %xmm14, 256(%rsp)
    
    movsd 80(%rsp), %xmm14
    movsd 208(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    divsd 216(%rsp), %xmm14
    movsd %xmm14, 264(%rsp)
    
    movsd 88(%rsp), %xmm14
    movsd 208(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    divsd 216(%rsp), %xmm14
    
    movsd 224(%rsp), %xmm15
    mulsd 184(%rsp), %xmm15
    movsd %xmm11, %xmm12
    mulsd %xmm8, %xmm12
    subsd %xmm12, %xmm15
    divsd 216(%rsp), %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm14, 272(%rsp)
    
    movq %r10, %rax
    imulq $40, %rax
    movsd 232(%rsp), %xmm12
    
    xorl %ebx, %ebx
.riemann_right_flux:
    cmpq $5, %rbx
    jge .next_face
    
    movsd 136(%rsp, %rbx, 8), %xmm0
    movsd 240(%rsp, %rbx, 8), %xmm1
    movsd 56(%rsp, %rbx, 8), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm12, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r9, %rax)
    addq $8, %rax
    incq %rbx
    jmp .riemann_right_flux
    
.use_fl:
    movq %r10, %rax
    imulq $40, %rax
    xorl %ebx, %ebx
.use_fl_loop:
    cmpq $5, %rbx
    jge .next_face
    movsd 96(%rsp, %rbx, 8), %xmm0
    movsd %xmm0, (%r9, %rax)
    addq $8, %rax
    incq %rbx
    jmp .use_fl_loop
    
.next_face:
    incq %r10
    jmp .loop_faces
    
.done:
    addq $352, %rsp
    popq %rbx
    ret
