.section .rodata
.align 8
half_val: .double 0.5

.text
.globl spark_riemann

spark_riemann:
    subq $400, %rsp
    
    movsd %xmm0, 200(%rsp)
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
    
    movsd 200(%rsp), %xmm14
    xorpd %xmm15, %xmm15
    
    comisd %xmm14, %xmm0
    jb .check_rL_pos
    jmp .check_rR
.check_rL_pos:
    comisd %xmm15, %xmm0
    ja .tiny_zero_flux
.check_rR:
    comisd %xmm14, %xmm7
    jb .check_rR_pos
    jmp .check_pL
.check_rR_pos:
    comisd %xmm15, %xmm7
    ja .tiny_zero_flux
.check_pL:
    comisd %xmm14, %xmm4
    jb .check_pL_pos
    jmp .check_pR
.check_pL_pos:
    comisd %xmm15, %xmm4
    ja .tiny_zero_flux
.check_pR:
    comisd %xmm14, %xmm11
    jb .check_pR_pos
    jmp .compute_main
.check_pR_pos:
    comisd %xmm15, %xmm11
    jna .compute_main
    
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
    
.compute_main:
    movsd %xmm5, %xmm14
    mulsd %xmm4, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14
    movsd %xmm14, 208(%rsp)
    
    movsd %xmm12, %xmm14
    mulsd %xmm11, %xmm14
    divsd %xmm7, %xmm14
    sqrtsd %xmm14, %xmm14
    movsd %xmm14, 216(%rsp)
    
    movsd %xmm1, %xmm14
    subsd 208(%rsp), %xmm14
    movsd %xmm8, %xmm15
    subsd 216(%rsp), %xmm15
    comisd %xmm15, %xmm14
    jbe .sl_is_left
    movsd %xmm15, %xmm14
.sl_is_left:
    movsd %xmm14, 224(%rsp)
    
    movsd %xmm1, %xmm14
    addsd 208(%rsp), %xmm14
    movsd %xmm8, %xmm15
    addsd 216(%rsp), %xmm15
    comisd %xmm15, %xmm14
    jae .sr_is_left
    movsd %xmm15, %xmm14
.sr_is_left:
    movsd %xmm14, 232(%rsp)
    
    movsd %xmm1, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm2, %xmm15
    mulsd %xmm2, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm3, %xmm15
    mulsd %xmm3, %xmm15
    addsd %xmm15, %xmm14
    
    movsd %xmm8, %xmm15
    mulsd %xmm8, %xmm15
    movsd %xmm9, %xmm12
    mulsd %xmm9, %xmm12
    addsd %xmm12, %xmm15
    movsd %xmm10, %xmm12
    mulsd %xmm10, %xmm12
    addsd %xmm12, %xmm15
    
    movsd %xmm0, (%rsp)
    movsd %xmm0, %xmm12
    mulsd %xmm1, %xmm12
    movsd %xmm12, 8(%rsp)
    movsd %xmm0, %xmm12
    mulsd %xmm2, %xmm12
    movsd %xmm12, 16(%rsp)
    movsd %xmm0, %xmm12
    mulsd %xmm3, %xmm12
    movsd %xmm12, 24(%rsp)
    movsd %xmm14, %xmm12
    mulsd %xmm0, %xmm12
    movsd half_val(%rip), %xmm13
    mulsd %xmm13, %xmm12
    addsd %xmm6, %xmm12
    movsd %xmm12, 32(%rsp)
    
    movsd %xmm7, 40(%rsp)
    movsd %xmm7, %xmm12
    mulsd %xmm8, %xmm12
    movsd %xmm12, 48(%rsp)
    movsd %xmm7, %xmm12
    mulsd %xmm9, %xmm12
    movsd %xmm12, 56(%rsp)
    movsd %xmm7, %xmm12
    mulsd %xmm10, %xmm12
    movsd %xmm12, 64(%rsp)
    movsd %xmm15, %xmm12
    mulsd %xmm7, %xmm12
    movsd half_val(%rip), %xmm13
    mulsd %xmm13, %xmm12
    movsd 48(%rsi, %r11), %xmm13
    addsd %xmm13, %xmm12
    movsd %xmm12, 72(%rsp)
    
    movsd 8(%rsp), %xmm12
    movsd %xmm12, 80(%rsp)
    movsd 8(%rsp), %xmm12
    mulsd %xmm1, %xmm12
    addsd %xmm4, %xmm12
    movsd %xmm12, 88(%rsp)
    movsd 8(%rsp), %xmm12
    mulsd %xmm2, %xmm12
    movsd %xmm12, 96(%rsp)
    movsd 8(%rsp), %xmm12
    mulsd %xmm3, %xmm12
    movsd %xmm12, 104(%rsp)
    movsd 32(%rsp), %xmm12
    addsd %xmm4, %xmm12
    mulsd %xmm1, %xmm12
    movsd %xmm12, 112(%rsp)
    
    movsd 48(%rsp), %xmm12
    movsd %xmm12, 120(%rsp)
    movsd 48(%rsp), %xmm12
    mulsd %xmm8, %xmm12
    addsd %xmm11, %xmm12
    movsd %xmm12, 128(%rsp)
    movsd 48(%rsp), %xmm12
    mulsd %xmm9, %xmm12
    movsd %xmm12, 136(%rsp)
    movsd 48(%rsp), %xmm12
    mulsd %xmm10, %xmm12
    movsd %xmm12, 144(%rsp)
    movsd 72(%rsp), %xmm12
    addsd %xmm11, %xmm12
    mulsd %xmm8, %xmm12
    movsd %xmm12, 152(%rsp)
    
    testq %r8, %r8
    jz .standard_solver
    
    movq (%rcx, %r10, 8), %rax
    testq %rax, %rax
    jnz .hybrid_path
    movq 8(%rcx, %r10, 8), %rax
    testq %rax, %rax
    jz .standard_solver
    
.hybrid_path:
    movsd 224(%rsp), %xmm14
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm14
    jg .hybrid_use_fl
    
    movsd 232(%rsp), %xmm14
    comisd %xmm15, %xmm14
    jl .hybrid_use_fr
    
    movq %r10, %rax
    imulq $40, %rax
    leaq (%r9, %rax), %r11
    
    movsd 232(%rsp), %xmm14
    subsd 224(%rsp), %xmm14
    
    xorl %ebx, %ebx
.hybrid_flux_loop:
    cmpq $5, %rbx
    jge .next_face
    
    movsd 80(%rsp, %rbx, 8), %xmm0
    movsd 120(%rsp, %rbx, 8), %xmm1
    movsd (%rsp, %rbx, 8), %xmm2
    movsd 40(%rsp, %rbx, 8), %xmm3
    
    movsd 232(%rsp), %xmm4
    mulsd %xmm0, %xmm4
    
    movsd 224(%rsp), %xmm5
    mulsd %xmm1, %xmm5
    subsd %xmm5, %xmm4
    
    movsd %xmm3, %xmm5
    subsd %xmm2, %xmm5
    
    movsd 232(%rsp), %xmm6
    mulsd 224(%rsp), %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm4
    
    divsd %xmm14, %xmm4
    movsd %xmm4, (%r11, %rbx, 8)
    
    incq %rbx
    jmp .hybrid_flux_loop
    
.hybrid_use_fl:
    movq %r10, %rax
    imulq $40, %rax
    leaq (%r9, %rax), %r11
    xorl %ebx, %ebx
.hybrid_copy_fl:
    cmpq $5, %rbx
    jge .next_face
    movsd 80(%rsp, %rbx, 8), %xmm14
    movsd %xmm14, (%r11, %rbx, 8)
    incq %rbx
    jmp .hybrid_copy_fl
    
.hybrid_use_fr:
    movq %r10, %rax
    imulq $40, %rax
    leaq (%r9, %rax), %r11
    xorl %ebx, %ebx
.hybrid_copy_fr:
    cmpq $5, %rbx
    jge .next_face
    movsd 120(%rsp, %rbx, 8), %xmm14
    movsd %xmm14, (%r11, %rbx, 8)
    incq %rbx
    jmp .hybrid_copy_fr
    
.standard_solver:
    movsd 224(%rsp), %xmm14
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm14
    jge .use_fl_standard
    
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    movsd 232(%rsp), %xmm12
    subsd %xmm8, %xmm12
    mulsd %xmm14, %xmm12
    
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    movsd 224(%rsp), %xmm13
    subsd %xmm1, %xmm13
    mulsd %xmm14, %xmm13
    
    subsd %xmm13, %xmm12
    addsd %xmm4, %xmm12
    subsd %xmm11, %xmm12
    
    movsd %xmm7, %xmm14
    movsd 232(%rsp), %xmm13
    subsd %xmm8, %xmm13
    mulsd %xmm14, %xmm13
    
    movsd %xmm0, %xmm14
    movsd 224(%rsp), %xmm15
    subsd %xmm1, %xmm15
    mulsd %xmm14, %xmm15
    
    subsd %xmm15, %xmm13
    divsd %xmm13, %xmm12
    movsd %xmm12, 240(%rsp)
    
    movsd %xmm0, %xmm14
    movsd 224(%rsp), %xmm15
    subsd %xmm1, %xmm15
    mulsd %xmm14, %xmm15
    movsd 240(%rsp), %xmm14
    subsd %xmm1, %xmm14
    mulsd %xmm15, %xmm14
    addsd %xmm4, %xmm14
    movsd %xmm14, 248(%rsp)
    
    movsd 224(%rsp), %xmm14
    subsd %xmm1, %xmm14
    movsd %xmm14, 256(%rsp)
    
    movsd 224(%rsp), %xmm14
    subsd 240(%rsp), %xmm14
    movsd %xmm14, 264(%rsp)
    
    movsd 232(%rsp), %xmm14
    subsd %xmm8, %xmm14
    movsd %xmm14, 272(%rsp)
    
    movsd 232(%rsp), %xmm14
    subsd 240(%rsp), %xmm14
    movsd %xmm14, 280(%rsp)
    
    movsd 240(%rsp), %xmm14
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm14
    jge .riemann_left
    
    movsd 232(%rsp), %xmm14
    comisd %xmm15, %xmm14
    jge .riemann_right
    
    movq %r10, %rax
    imulq $40, %rax
    leaq (%r9, %rax), %r11
    xorl %ebx, %ebx
.copy_fr_riemann:
    cmpq $5, %rbx
    jge .next_face
    movsd 120(%rsp, %rbx, 8), %xmm14
    movsd %xmm14, (%r11, %rbx, 8)
    incq %rbx
    jmp .copy_fr_riemann
    
.riemann_left:
    movsd 224(%rsp), %xmm12
    movsd %xmm12, 288(%rsp)
    
    movsd (%rsp), %xmm14
    movsd 256(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    divsd 264(%rsp), %xmm14
    movsd %xmm14, 160(%rsp)
    
    movsd 160(%rsp), %xmm14
    mulsd 240(%rsp), %xmm14
    movsd %xmm14, 168(%rsp)
    
    movsd 16(%rsp), %xmm14
    movsd 256(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    divsd 264(%rsp), %xmm14
    movsd %xmm14, 176(%rsp)
    
    movsd 24(%rsp), %xmm14
    movsd 256(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    divsd 264(%rsp), %xmm14
    movsd %xmm14, 184(%rsp)
    
    movsd 32(%rsp), %xmm14
    movsd 256(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    divsd 264(%rsp), %xmm14
    
    movsd 248(%rsp), %xmm15
    mulsd 240(%rsp), %xmm15
    movsd %xmm4, %xmm12
    mulsd %xmm1, %xmm12
    subsd %xmm12, %xmm15
    divsd 264(%rsp), %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm14, 192(%rsp)
    
    movq %r10, %rax
    imulq $40, %rax
    leaq (%r9, %rax), %r11
    movsd 288(%rsp), %xmm12
    
    xorl %ebx, %ebx
.riemann_left_flux:
    cmpq $5, %rbx
    jge .next_face
    
    movsd 80(%rsp, %rbx, 8), %xmm14
    movsd 160(%rsp, %rbx, 8), %xmm15
    movsd (%rsp, %rbx, 8), %xmm13
    subsd %xmm13, %xmm15
    mulsd %xmm12, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm14, (%r11, %rbx, 8)
    
    incq %rbx
    jmp .riemann_left_flux
    
.riemann_right:
    movsd 232(%rsp), %xmm12
    movsd %xmm12, 288(%rsp)
    
    movsd 40(%rsp), %xmm14
    movsd 272(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    divsd 280(%rsp), %xmm14
    movsd %xmm14, 160(%rsp)
    
    movsd 160(%rsp), %xmm14
    mulsd 240(%rsp), %xmm14
    movsd %xmm14, 168(%rsp)
    
    movsd 56(%rsp), %xmm14
    movsd 272(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    divsd 280(%rsp), %xmm14
    movsd %xmm14, 176(%rsp)
    
    movsd 64(%rsp), %xmm14
    movsd 272(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    divsd 280(%rsp), %xmm14
    movsd %xmm14, 184(%rsp)
    
    movsd 72(%rsp), %xmm14
    movsd 272(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    divsd 280(%rsp), %xmm14
    
    movsd 248(%rsp), %xmm15
    mulsd 240(%rsp), %xmm15
    movsd %xmm11, %xmm12
    mulsd %xmm8, %xmm12
    subsd %xmm12, %xmm15
    divsd 280(%rsp), %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm14, 192(%rsp)
    
    movq %r10, %rax
    imulq $40, %rax
    leaq (%r9, %rax), %r11
    movsd 288(%rsp), %xmm12
    
    xorl %ebx, %ebx
.riemann_right_flux:
    cmpq $5, %rbx
    jge .next_face
    
    movsd 120(%rsp, %rbx, 8), %xmm14
    movsd 160(%rsp, %rbx, 8), %xmm15
    movsd 40(%rsp, %rbx, 8), %xmm13
    subsd %xmm13, %xmm15
    mulsd %xmm12, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm14, (%r11, %rbx, 8)
    
    incq %rbx
    jmp .riemann_right_flux
    
.use_fl_standard:
    movq %r10, %rax
    imulq $40, %rax
    leaq (%r9, %rax), %r11
    xorl %ebx, %ebx
.copy_fl_standard:
    cmpq $5, %rbx
    jge .next_face
    movsd 80(%rsp, %rbx, 8), %xmm14
    movsd %xmm14, (%r11, %rbx, 8)
    incq %rbx
    jmp .copy_fl_standard
    
.next_face:
    incq %r10
    jmp .loop_faces
    
.done:
    addq $400, %rsp
    ret
