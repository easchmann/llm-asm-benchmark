.globl cg
.text
.align 16

cg:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $96, %rsp
    
    movq 16(%rbp), %r10     # work pointer (7th argument on stack)
    
    # Calculate n = nx * ny * nz
    movq %rdi, %rax
    imulq %rsi, %rax
    imulq %rdx, %rax
    movq %rax, %r11         # r11 = n
    
    # Save parameters for subroutine use (corrected offsets, no overlap)
    movq %rdi, -48(%rbp)    # nx
    movq %rsi, -56(%rbp)    # ny
    movq %rdx, -64(%rbp)    # nz
    
    # Check for zero iterations
    testq %rcx, %rcx
    jz .handle_zero_iters
    
    # Compute initial residual: r = b - A*x
    movq %r9, %rsi
    movq %r10, %rdi
    call .apply_laplacian
    
    # r = b - A*x
    xorq %r15, %r15
.init_residual_loop:
    cmpq %r11, %r15
    jge .init_residual_done
    movsd (%r8, %r15, 8), %xmm0
    subsd (%r10, %r15, 8), %xmm0
    movsd %xmm0, (%r10, %r15, 8)
    incq %r15
    jmp .init_residual_loop
    
.init_residual_done:
    # Copy r to p (work[n:2n])
    xorq %r15, %r15
    leaq (%r10, %r11, 8), %r12
.copy_to_p:
    cmpq %r11, %r15
    jge .copy_done
    movsd (%r10, %r15, 8), %xmm0
    movsd %xmm0, (%r12, %r15, 8)
    incq %r15
    jmp .copy_to_p
    
.copy_done:
    xorq %r13, %r13
    
.cg_loop:
    cmpq %rcx, %r13
    jge .cg_done
    
    # Compute r.r
    xorq %r15, %r15
    pxor %xmm0, %xmm0
.r_dot_r_loop:
    cmpq %r11, %r15
    jge .r_dot_r_done
    movsd (%r10, %r15, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    incq %r15
    jmp .r_dot_r_loop
    
.r_dot_r_done:
    movsd %xmm0, -72(%rbp)
    
    # Compute A*p into work[2n:3n]
    movq %r12, %rsi
    leaq (%r10, %r11, 8), %rdi
    leaq (%rdi, %r11, 8), %rdi
    call .apply_laplacian
    
    # Compute p.Ap
    xorq %r15, %r15
    pxor %xmm0, %xmm0
.p_dot_ap_loop:
    cmpq %r11, %r15
    jge .p_dot_ap_done
    movsd (%r12, %r15, 8), %xmm1
    movsd (%rdi, %r15, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %r15
    jmp .p_dot_ap_loop
    
.p_dot_ap_done:
    movsd %xmm0, -80(%rbp)
    
    # alpha = r.r / p.Ap
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -88(%rbp)
    
    # x = x + alpha*p
    xorq %r15, %r15
.x_update_loop:
    cmpq %r11, %r15
    jge .x_update_done
    movsd (%r9, %r15, 8), %xmm0
    movsd -88(%rbp), %xmm1
    movsd (%r12, %r15, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r9, %r15, 8)
    incq %r15
    jmp .x_update_loop
    
.x_update_done:
    # r = r - alpha*Ap
    xorq %r15, %r15
.r_update_loop:
    cmpq %r11, %r15
    jge .r_update_done
    movsd (%r10, %r15, 8), %xmm0
    movsd -88(%rbp), %xmm1
    movsd (%rdi, %r15, 8), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%r10, %r15, 8)
    incq %r15
    jmp .r_update_loop
    
.r_update_done:
    # Compute new r.r
    xorq %r15, %r15
    pxor %xmm1, %xmm1
.new_r_dot_r_loop:
    cmpq %r11, %r15
    jge .new_r_dot_r_done
    movsd (%r10, %r15, 8), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    incq %r15
    jmp .new_r_dot_r_loop
    
.new_r_dot_r_done:
    # beta = new_r.r / old_r.r
    movsd -72(%rbp), %xmm0
    divsd %xmm0, %xmm1
    
    # p = r + beta*p
    xorq %r15, %r15
.p_update_loop:
    cmpq %r11, %r15
    jge .p_update_done
    movsd (%r10, %r15, 8), %xmm0
    movsd (%r12, %r15, 8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, (%r12, %r15, 8)
    incq %r15
    jmp .p_update_loop
    
.p_update_done:
    incq %r13
    jmp .cg_loop
    
.cg_done:
    xorq %r15, %r15
    pxor %xmm0, %xmm0
.final_loop:
    cmpq %r11, %r15
    jge .final_done
    movsd (%r10, %r15, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    incq %r15
    jmp .final_loop
    
.final_done:
    jmp .exit
    
.handle_zero_iters:
    movq %r9, %rsi
    movq %r10, %rdi
    call .apply_laplacian
    
    xorq %r15, %r15
.zero_r_loop:
    cmpq %r11, %r15
    jge .zero_r_done
    movsd (%r8, %r15, 8), %xmm0
    subsd (%r10, %r15, 8), %xmm0
    movsd %xmm0, (%r10, %r15, 8)
    incq %r15
    jmp .zero_r_loop
    
.zero_r_done:
    xorq %r15, %r15
    pxor %xmm0, %xmm0
.zero_final:
    cmpq %r11, %r15
    jge .zero_final_done
    movsd (%r10, %r15, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    incq %r15
    jmp .zero_final
    
.zero_final_done:
.exit:
    addq $96, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq

.apply_laplacian:
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq -48(%rbp), %r12
    movq -56(%rbp), %r13
    movq -64(%rbp), %r14
    
    movq %r13, %r15
    imulq %r14, %r15
    
    xorq %rax, %rax
.lap_i_loop:
    cmpq %r12, %rax
    jge .lap_done
    
    xorq %rbx, %rbx
.lap_j_loop:
    cmpq %r13, %rbx
    jge .lap_i_inc
    
    xorq %rcx, %rcx
.lap_k_loop:
    cmpq %r14, %rcx
    jge .lap_j_inc
    
    movq %rax, %rdx
    imulq %r13, %rdx
    addq %rbx, %rdx
    imulq %r14, %rdx
    addq %rcx, %rdx
    
    movsd (%rsi, %rdx, 8), %xmm0
    movsd .six(%rip), %xmm1
    mulsd %xmm1, %xmm0
    
    cmpq $0, %rax
    je .skip_im
    movq %rdx, %r8
    subq %r15, %r8
    subsd (%rsi, %r8, 8), %xmm0
.skip_im:
    
    movq %rax, %r8
    incq %r8
    cmpq %r12, %r8
    jge .skip_ip
    movq %rdx, %r8
    addq %r15, %r8
    subsd (%rsi, %r8, 8), %xmm0
.skip_ip:
    
    cmpq $0, %rbx
    je .skip_jm
    movq %rdx, %r8
    subq %r14, %r8
    subsd (%rsi, %r8, 8), %xmm0
.skip_jm:
    
    movq %rbx, %r8
    incq %r8
    cmpq %r13, %r8
    jge .skip_jp
    movq %rdx, %r8
    addq %r14, %r8
    subsd (%rsi, %r8, 8), %xmm0
.skip_jp:
    
    cmpq $0, %rcx
    je .skip_km
    movq %rdx, %r8
    decq %r8
    subsd (%rsi, %r8, 8), %xmm0
.skip_km:
    
    movq %rcx, %r8
    incq %r8
    cmpq %r14, %r8
    jge .skip_kp
    movq %rdx, %r8
    incq %r8
    subsd (%rsi, %r8, 8), %xmm0
.skip_kp:
    
    movsd %xmm0, (%rdi, %rdx, 8)
    
    incq %rcx
    jmp .lap_k_loop
    
.lap_j_inc:
    incq %rbx
    jmp .lap_j_loop
    
.lap_i_inc:
    incq %rax
    jmp .lap_i_loop
    
.lap_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    retq

.section .rodata
.align 8
.six: .double 6.0
