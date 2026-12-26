.globl cg
.text
.align 16

cg:
    # Arguments: %rdi=nx, %rsi=ny, %rdx=nz, %rcx=iters, %r8=b, %r9=x, 8(%rsp)=work
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp
    
    movq 16(%rbp), %r10     # work pointer
    
    # Calculate n = nx * ny * nz
    movq %rdi, %rax
    imulq %rsi, %rax
    imulq %rdx, %rax
    movq %rax, %r11         # r11 = n
    
    # Save parameters for subroutine use
    movq %rdi, -48(%rbp)    # nx
    movq %rsi, -40(%rbp)    # ny
    movq %rdx, -32(%rbp)    # nz
    
    # Check for zero iterations
    testq %rcx, %rcx
    jz .handle_zero_iters
    
    # Compute initial residual: r = b - A*x
    movq %r9, %rsi          # input: x
    movq %r10, %rdi         # output: r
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
    leaq (%r10, %r11, 8), %r12   # r12 points to work[n]
.copy_to_p:
    cmpq %r11, %r15
    jge .copy_done
    movsd (%r10, %r15, 8), %xmm0
    movsd %xmm0, (%r12, %r15, 8)
    incq %r15
    jmp .copy_to_p
    
.copy_done:
    xorq %r13, %r13         # iteration counter
    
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
    movsd %xmm0, -24(%rbp)  # save r.r
    
    # Compute A*p into work[2n:3n]
    movq %r12, %rsi         # rsi points to p
    leaq (%r10, %r11, 16), %rdi  # rdi points to work[2n]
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
    movsd %xmm0, -16(%rbp)  # save p.Ap
    
    # alpha = r.r / p.Ap
    movsd -24(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -8(%rbp)   # save alpha
    
    # x = x + alpha*p
    xorq %r15, %r15
.x_update_loop:
    cmpq %r11, %r15
    jge .x_update_done
    movsd (%r9, %r15, 8), %xmm0
    movsd -8(%rbp), %xmm1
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
    movsd -8(%rbp), %xmm1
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
    movsd -24(%rbp), %xmm0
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
    # Return final r.r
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
    
    # r = b - A*x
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
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq


.apply_laplacian:
    # Input: %rsi = input array, %rdi = output array
    movq -48(%rbp), %r12    # nx
    movq -40(%rbp), %r13    # ny
    movq -32(%rbp), %r14    # nz
    
    xorq %rbx, %rbx         # i
.lap_i_loop:
    cmpq %r12, %rbx
    jge .lap_done
    
    xorq %rcx, %rcx         # j
.lap_j_loop:
    cmpq %r13, %rcx
    jge .lap_i_inc
    
    xorq %rdx, %rdx         # k
.lap_k_loop:
    cmpq %r14, %rdx
    jge .lap_j_inc
    
    # idx = (i*ny + j)*nz + k
    movq %rbx, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    imulq %r14, %rax
    addq %rdx, %rax
    
    movsd (%rsi, %rax, 8), %xmm0
    mulsd .six(%rip), %xmm0
    
    # i-1: subtract if i > 0
    cmpq $0, %rbx
    je .skip_im
    movq %rax, %r15
    subq %r13, %r15
    imulq %r14, %r15
    subsd (%rsi, %r15, 8), %xmm0
.skip_im:
    
    # i+1: subtract if i < nx-1
    movq %rbx, %r15
    incq %r15
    cmpq %r12, %r15
    jge .skip_ip
    movq %rax, %r15
    movq %r13, %rax
    imulq %r14, %rax
    addq %rax, %r15
    subsd (%rsi, %r15, 8), %xmm0
.skip_ip:
    
    # j-1: subtract if j > 0
    cmpq $0, %rcx
    je .skip_jm
    movq %rax, %r15
    subq %r14, %r15
    subsd (%rsi, %r15, 8), %xmm0
.skip_jm:
    
    # j+1: subtract if j < ny-1
    movq %rcx, %r15
    incq %r15
    cmpq %r13, %r15
    jge .skip_jp
    movq %rax, %r15
    addq %r14, %r15
    subsd (%rsi, %r15, 8), %xmm0
.skip_jp:
    
    # k-1: subtract if k > 0
    cmpq $0, %rdx
    je .skip_km
    movq %rax, %r15
    decq %r15
    subsd (%rsi, %r15, 8), %xmm0
.skip_km:
    
    # k+1: subtract if k < nz-1
    movq %rdx, %r15
    incq %r15
    cmpq %r14, %r15
    jge .skip_kp
    movq %rax, %r15
    incq %r15
    subsd (%rsi, %r15, 8), %xmm0
.skip_kp:
    
    movsd %xmm0, (%rdi, %rax, 8)
    
    incq %rdx
    jmp .lap_k_loop
    
.lap_j_inc:
    incq %rcx
    jmp .lap_j_loop
    
.lap_i_inc:
    incq %rbx
    jmp .lap_i_loop
    
.lap_done:
    retq

.rodata
.align 8
.six: .double 6.0
