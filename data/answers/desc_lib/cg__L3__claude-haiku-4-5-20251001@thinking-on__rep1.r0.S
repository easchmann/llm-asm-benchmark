.globl cg
.text
.align 16

cg:
    # Arguments: rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, [rsp+8]=work
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 64
    
    mov r10, [rbp + 16]     # work pointer
    
    # Calculate n = nx * ny * nz
    mov rax, rdi
    imul rax, rsi
    imul rax, rdx
    mov r11, rax            # r11 = n
    
    # Save parameters for subroutine use
    mov [rbp - 48], rdi     # nx
    mov [rbp - 40], rsi     # ny
    mov [rbp - 32], rdx     # nz
    
    # Check for zero iterations
    test rcx, rcx
    jz .handle_zero_iters
    
    # Compute initial residual: r = b - A*x
    mov rsi, r9             # input: x
    mov rdi, r10            # output: r
    call .apply_laplacian
    
    # r = b - A*x (overwrite computed A*x)
    xor r15, r15
.init_residual_loop:
    cmp r15, r11
    jge .init_residual_done
    movsd xmm0, [r8 + r15*8]
    subsd xmm0, [r10 + r15*8]
    movsd [r10 + r15*8], xmm0
    inc r15
    jmp .init_residual_loop
    
.init_residual_done:
    # Copy r to p
    xor r15, r15
.copy_to_p:
    cmp r15, r11
    jge .copy_done
    movsd xmm0, [r10 + r15*8]
    movsd [r10 + r11*8 + r15*8], xmm0
    inc r15
    jmp .copy_to_p
    
.copy_done:
    xor r12, r12            # iteration counter
    
.cg_loop:
    cmp r12, rcx
    jge .cg_done
    
    # Compute r.r
    xor r15, r15
    pxor xmm0, xmm0
.r_dot_r_loop:
    cmp r15, r11
    jge .r_dot_r_done
    movsd xmm1, [r10 + r15*8]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    inc r15
    jmp .r_dot_r_loop
    
.r_dot_r_done:
    movsd [rbp - 24], xmm0  # save r.r
    
    # Compute A*p into work[2n:3n]
    lea rsi, [r10 + r11*8]
    lea rdi, [r10 + 2*r11*8]
    call .apply_laplacian
    
    # Compute p.Ap
    xor r15, r15
    pxor xmm0, xmm0
.p_dot_ap_loop:
    cmp r15, r11
    jge .p_dot_ap_done
    movsd xmm1, [r10 + r11*8 + r15*8]
    movsd xmm2, [r10 + 2*r11*8 + r15*8]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    inc r15
    jmp .p_dot_ap_loop
    
.p_dot_ap_done:
    movsd [rbp - 16], xmm0  # save p.Ap
    
    # alpha = r.r / p.Ap
    movsd xmm0, [rbp - 24]
    movsd xmm1, [rbp - 16]
    divsd xmm0, xmm1
    movsd [rbp - 8], xmm0   # save alpha
    
    # x = x + alpha*p
    xor r15, r15
.x_update_loop:
    cmp r15, r11
    jge .x_update_done
    movsd xmm0, [r9 + r15*8]
    movsd xmm1, [rbp - 8]
    movsd xmm2, [r10 + r11*8 + r15*8]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    movsd [r9 + r15*8], xmm0
    inc r15
    jmp .x_update_loop
    
.x_update_done:
    # r = r - alpha*Ap
    xor r15, r15
.r_update_loop:
    cmp r15, r11
    jge .r_update_done
    movsd xmm0, [r10 + r15*8]
    movsd xmm1, [rbp - 8]
    movsd xmm2, [r10 + 2*r11*8 + r15*8]
    mulsd xmm1, xmm2
    subsd xmm0, xmm1
    movsd [r10 + r15*8], xmm0
    inc r15
    jmp .r_update_loop
    
.r_update_done:
    # Compute new r.r
    xor r15, r15
    pxor xmm1, xmm1
.new_r_dot_r_loop:
    cmp r15, r11
    jge .new_r_dot_r_done
    movsd xmm2, [r10 + r15*8]
    mulsd xmm2, xmm2
    addsd xmm1, xmm2
    inc r15
    jmp .new_r_dot_r_loop
    
.new_r_dot_r_done:
    # beta = new_r.r / old_r.r
    movsd xmm0, [rbp - 24]
    divsd xmm1, xmm0
    
    # p = r + beta*p
    xor r15, r15
.p_update_loop:
    cmp r15, r11
    jge .p_update_done
    movsd xmm0, [r10 + r15*8]
    movsd xmm2, [r10 + r11*8 + r15*8]
    mulsd xmm2, xmm1
    addsd xmm0, xmm2
    movsd [r10 + r11*8 + r15*8], xmm0
    inc r15
    jmp .p_update_loop
    
.p_update_done:
    inc r12
    jmp .cg_loop
    
.cg_done:
    # Return final r.r
    xor r15, r15
    pxor xmm0, xmm0
.final_loop:
    cmp r15, r11
    jge .final_done
    movsd xmm1, [r10 + r15*8]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    inc r15
    jmp .final_loop
    
.final_done:
    jmp .exit
    
.handle_zero_iters:
    # Compute A*x
    mov rsi, r9
    mov rdi, r10
    call .apply_laplacian
    
    # r = b - A*x
    xor r15, r15
.zero_r_loop:
    cmp r15, r11
    jge .zero_r_done
    movsd xmm0, [r8 + r15*8]
    subsd xmm0, [r10 + r15*8]
    movsd [r10 + r15*8], xmm0
    inc r15
    jmp .zero_r_loop
    
.zero_r_done:
    # Return r.r
    xor r15, r15
    pxor xmm0, xmm0
.zero_final:
    cmp r15, r11
    jge .zero_final_done
    movsd xmm1, [r10 + r15*8]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    inc r15
    jmp .zero_final
    
.zero_final_done:
.exit:
    add rsp, 64
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret


.apply_laplacian:
    # rsi = input, rdi = output
    mov r12, [rbp - 48]  # nx
    mov r13, [rbp - 40]  # ny
    mov r14, [rbp - 32]  # nz
    
    mov r8, r13
    imul r8, r14         # stride for i: ny*nz
    
    xor rbx, rbx         # i
.lap_i:
    cmp rbx, r12
    jge .lap_done
    
    xor r8, r8           # j
.lap_j:
    cmp r8, r13
    jge .lap_j_inc
    
    xor r9, r9           # k
.lap_k:
    cmp r9, r14
    jge .lap_k_inc
    
    # Index: (i*ny + j)*nz + k
    mov rax, rbx
    imul rax, r13
    add rax, r8
    imul rax, r14
    add rax, r9
    
    movsd xmm0, [rsi + rax*8]
    mulsd xmm0, [.six]
    
    # i-1
    cmp rbx, 0
    je .skip_im
    mov rcx, rax
    sub rcx, [r13*r14]   # Can't compute this way; compute offset
    mov r10, r13
    imul r10, r14
    sub rcx, r10
    subsd xmm0, [rsi + rcx*8]
.skip_im:
    
    # i+1
    mov rcx, rbx
    inc rcx
    cmp rcx, r12
    jge .skip_ip
    mov rcx, rax
    mov r10, r13
    imul r10, r14
    add rcx, r10
    subsd xmm0, [rsi + rcx*8]
.skip_ip:
    
    # j-1
    cmp r8, 0
    je .skip_jm
    mov rcx, rax
    sub rcx, r14
    subsd xmm0, [rsi + rcx*8]
.skip_jm:
    
    # j+1
    mov rcx, r8
    inc rcx
    cmp rcx, r13
    jge .skip_jp
    mov rcx, rax
    add rcx, r14
    subsd xmm0, [rsi + rcx*8]
.skip_jp:
    
    # k-1
    cmp r9, 0
    je .skip_km
    mov rcx, rax
    dec rcx
    subsd xmm0, [rsi + rcx*8]
.skip_km:
    
    # k+1
    mov rcx, r9
    inc rcx
    cmp rcx, r14
    jge .skip_kp
    mov rcx, rax
    inc rcx
    subsd xmm0, [rsi + rcx*8]
.skip_kp:
    
    movsd [rdi + rax*8], xmm0
    
    inc r9
    jmp .lap_k
    
.lap_k_inc:
    inc r8
    jmp .lap_j
    
.lap_j_inc:
    inc rbx
    jmp .lap_i
    
.lap_done:
    ret

.rodata
.align 8
.six: .double 6.0
