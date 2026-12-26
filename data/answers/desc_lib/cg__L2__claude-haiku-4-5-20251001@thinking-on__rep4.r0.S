.text
.globl cg

cg:
    # Arguments: rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, [rsp+8]=work
    # Returns: xmm0 = r_iters^T r_iters
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 80
    
    # Local storage (relative to rbp):
    # -8: nx, -16: ny, -24: nz, -32: iters
    # -40: b, -48: x, -56: work
    # -64: grid_size, -72: ny*nz (stride for i)
    # -80: rrr (residual norm squared)
    
    mov [rbp-8], rdi      # nx
    mov [rbp-16], rsi     # ny
    mov [rbp-24], rdx     # nz
    mov [rbp-32], rcx     # iters
    mov [rbp-40], r8      # b
    mov [rbp-48], r9      # x
    mov r8, [rbp+16]      # work (7th argument)
    mov [rbp-56], r8
    
    # Calculate grid_size = nx * ny * nz
    mov rax, rdi
    imul rax, rsi
    imul rax, rdx
    mov [rbp-64], rax
    
    # Calculate ny*nz (stride in i dimension)
    mov rax, rsi
    imul rax, rdx
    mov [rbp-72], rax
    
    # Check if iters == 0
    test rcx, rcx
    jz .cg_ret_zero
    
    # pointers to work arrays: r = work[0..n-1], p = work[n..2n-1], Ap = work[2n..3n-1]
    mov r10, [rbp-56]     # r10 = work
    mov r11, rax          # r11 = grid_size (in rax from above)
    
    # === Step 1: Compute r = b - A*x ===
    # Apply Laplacian to x, store in Ap
    mov rax, r10
    mov rcx, [rbp-64]
    lea rax, [rax + rcx*8*2]  # rax = Ap = work + 2*grid_size*8
    
    # Apply Laplacian to x -> Ap
    xor r12, r12          # loop index
    mov r13, [rbp-64]     # grid_size
    mov r9, [rbp-48]      # x
    
.apply_lap_loop:
    cmp r12, r13
    jge .apply_lap_done
    
    # Compute index (i,j,k) from linear index r12
    mov rbx, r12
    xor rdx, rdx
    mov rcx, [rbp-24]     # nz
    div rcx               # rax = (r12 / nz), rdx = k
    mov r14, rdx          # r14 = k
    mov rbx, rax
    xor rdx, rdx
    mov rcx, [rbp-16]     # ny
    div rcx               # rax = i, rdx = j
    mov r15, rdx          # r15 = j
    mov r8, rax           # r8 = i
    
    # Load x[r12]
    movsd xmm0, [r9 + r12*8]
    
    # Result = 6*x[r12]
    movsd xmm1, xmm0
    mulsd xmm1, [.const_6]
    
    # Subtract neighbors (boundary=0 outside grid)
    # x[i-1,j,k]: subtract if i > 0
    test r8, r8
    jz .skip_im1
    mov rcx, r12
    sub rcx, [rbp-72]
    subsd xmm1, [r9 + rcx*8]
.skip_im1:
    
    # x[i+1,j,k]: subtract if i < nx-1
    mov rcx, r8
    inc rcx
    cmp rcx, [rbp-8]
    jge .skip_ip1
    mov rcx, r12
    add rcx, [rbp-72]
    subsd xmm1, [r9 + rcx*8]
.skip_ip1:
    
    # x[i,j-1,k]: subtract if j > 0
    test r15, r15
    jz .skip_jm1
    mov rcx, r12
    sub rcx, [rbp-24]
    subsd xmm1, [r9 + rcx*8]
.skip_jm1:
    
    # x[i,j+1,k]: subtract if j < ny-1
    mov rcx, r15
    inc rcx
    cmp rcx, [rbp-16]
    jge .skip_jp1
    mov rcx, r12
    add rcx, [rbp-24]
    subsd xmm1, [r9 + rcx*8]
.skip_jp1:
    
    # x[i,j,k-1]: subtract if k > 0
    test r14, r14
    jz .skip_km1
    mov rcx, r12
    dec rcx
    subsd xmm1, [r9 + rcx*8]
.skip_km1:
    
    # x[i,j,k+1]: subtract if k < nz-1
    mov rcx, r14
    inc rcx
    cmp rcx, [rbp-24]
    jge .skip_kp1
    mov rcx, r12
    inc rcx
    subsd xmm1, [r9 + rcx*8]
.skip_kp1:
    
    # Store in Ap[r12]
    movsd [rax + r12*8], xmm1
    
    inc r12
    jmp .apply_lap_loop
    
.apply_lap_done:
    # Now compute r = b - Ap
    mov r10, [rbp-56]     # work
    mov r11, [rbp-40]     # b
    mov r12, [rbp-64]
    lea r8, [r10 + r12*8*2]  # Ap
    
    xor r13, r13
.compute_r_loop:
    cmp r13, r12
    jge .compute_r_done
    
    movsd xmm0, [r11 + r13*8]
    subsd xmm0, [r8 + r13*8]
    movsd [r10 + r13*8], xmm0
    
    inc r13
    jmp .compute_r_loop
    
.compute_r_done:
    # Copy r to p: p = r
    mov r10, [rbp-56]
    mov r12, [rbp-64]
    lea r11, [r10 + r12*8]    # p
    
    xor r13, r13
.copy_p_loop:
    cmp r13, r12
    jge .copy_p_done
    
    movsd xmm0, [r10 + r13*8]
    movsd [r11 + r13*8], xmm0
    
    inc r13
    jmp .copy_p_loop
    
.copy_p_done:
    # Compute rrr = r^T * r
    xorpd xmm0, xmm0
    mov r10, [rbp-56]
    mov r12, [rbp-64]
    xor r13, r13
    
.dot_r_loop:
    cmp r13, r12
    jge .dot_r_done
    
    movsd xmm1, [r10 + r13*8]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    
    inc r13
    jmp .dot_r_loop
    
.dot_r_done:
    movsd [rbp-80], xmm0
    
    # === Main CG loop ===
    xor r14, r14          # loop counter (m)
    mov r13, [rbp-32]     # iters
    
.cg_main_loop:
    cmp r14, r13
    jge .cg_main_done
    
    mov r10, [rbp-56]     # work
    mov r12, [rbp-64]
    lea r11, [r10 + r12*8]    # p
    lea r15, [r10 + r12*8*2]  # Ap
    
    # Apply Laplacian to p -> Ap
    xor rbx, rbx
.apply_lap_p_loop:
    cmp rbx, r12
    jge .apply_lap_p_done
    
    # Compute (i,j,k) from rbx
    mov rax, rbx
    xor rdx, rdx
    mov rcx, [rbp-24]
    div rcx
    mov r14, rdx
    mov rax, [rbp-16]
    mov rcx, rax
    
    mov rax, rbx
    xor rdx, rdx
    mov rcx, [rbp-24]
    div rcx
    mov r14, rdx
    
    mov rax, rbx
    xor rdx, rdx
    mov rcx, [rbp-24]
    div rcx
    mov r14, rdx
    mov rax, [rbp-16]
    xor rdx, rdx
    mov rcx, [rbp-16]
    div rcx
    mov r8, rax
    mov r15d, edx
    
    # Load p[rbx]
    movsd xmm0, [r11 + rbx*8]
    
    # Result = 6*p[rbx]
    movsd xmm1, xmm0
    mulsd xmm1, [.const_6]
    
    # Subtract neighbors
    test r8, r8
    jz .skip_ip1_p
    mov rcx, rbx
    sub rcx, [rbp-72]
    subsd xmm1, [r11 + rcx*8]
.skip_ip1_p:
    
    mov rcx, r8
    inc rcx
    cmp rcx, [rbp-8]
    jge .skip_im1_p
    mov rcx, rbx
    add rcx, [rbp-72]
    subsd xmm1, [r11 + rcx*8]
.skip_im1_p:
    
    test r15, r15
    jz .skip_jm1_p
    mov rcx, rbx
    sub rcx, [rbp-24]
    subsd xmm1, [r11 + rcx*8]
.skip_jm1_p:
    
    mov rcx, r15
    inc rcx
    cmp rcx, [rbp-16]
    jge .skip_jp1_p
    mov rcx, rbx
    add rcx, [rbp-24]
    subsd xmm1, [r11 + rcx*8]
.skip_jp1_p:
    
    test r14, r14
    jz .skip_km1_p
    mov rcx, rbx
    dec rcx
    subsd xmm1, [r11 + rcx*8]
.skip_km1_p:
    
    mov rcx, r14
    inc rcx
    cmp rcx, [rbp-24]
    jge .skip_kp1_p
    mov rcx, rbx
    inc rcx
    subsd xmm1, [r11 + rcx*8]
.skip_kp1_p:
    
    movsd [r15 + rbx*8], xmm1
    
    inc rbx
    jmp .apply_lap_p_loop
    
.apply_lap_p_done:
    # Compute pAp = p^T * Ap
    xorpd xmm2, xmm2
    xor rbx, rbx
.pap_loop:
    cmp rbx, r12
    jge .pap_done
    
    movsd xmm0, [r11 + rbx*8]
    movsd xmm1, [r15 + rbx*8]
    mulsd xmm0, xmm1
    addsd xmm2, xmm0
    
    inc rbx
    jmp .pap_loop
    
.pap_done:
    # alpha = rrr / pAp
    movsd xmm0, [rbp-80]
    divsd xmm0, xmm2      # xmm0 = alpha
    
    # x += alpha * p
    mov r9, [rbp-48]
    xor rbx, rbx
.update_x_loop:
    cmp rbx, r12
    jge .update_x_done
    
    movsd xmm1, [r11 + rbx*8]
    mulsd xmm1, xmm0
    addsd xmm1, [r9 + rbx*8]
    movsd [r9 + rbx*8], xmm1
    
    inc rbx
    jmp .update_x_loop
    
.update_x_done:
    # r -= alpha * Ap
    xor rbx, rbx
.update_r_loop:
    cmp rbx, r12
    jge .update_r_done
    
    movsd xmm1, [r15 + rbx*8]
    mulsd xmm1, xmm0
    subsd xmm1, [r10 + rbx*8]
    movsd [r10 + rbx*8], xmm1
    
    inc rbx
    jmp .update_r_loop
    
.update_r_done:
    # Compute rrr_new = r^T * r
    xorpd xmm3, xmm3
    xor rbx, rbx
.rrr_new_loop:
    cmp rbx, r12
    jge .rrr_new_done
    
    movsd xmm1, [r10 + rbx*8]
    mulsd xmm1, xmm1
    addsd xmm3, xmm1
    
    inc rbx
    jmp .rrr_new_loop
    
.rrr_new_done:
    # beta = rrr_new / rrr
    movsd xmm4, [rbp-80]
    divsd xmm3, xmm4      # xmm3 = beta
    
    # p = r + beta * p
    xor rbx, rbx
.update_p_loop:
    cmp rbx, r12
    jge .update_p_done
    
    movsd xmm1, [r11 + rbx*8]
    mulsd xmm1, xmm3
    addsd xmm1, [r10 + rbx*8]
    movsd [r11 + rbx*8], xmm1
    
    inc rbx
    jmp .update_p_loop
    
.update_p_done:
    # rrr = rrr_new
    movsd xmm0, xmm3
    movsd [rbp-80], xmm0
    
    mov r14, r14          # dummy, will be incremented below
    inc r14
    jmp .cg_main_loop
    
.cg_main_done:
    movsd xmm0, [rbp-80]
    jmp .done
    
.cg_ret_zero:
    xorpd xmm0, xmm0
    
.done:
    add rsp, 80
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.section .rodata
.align 8
.const_6:
    .double 6.0
