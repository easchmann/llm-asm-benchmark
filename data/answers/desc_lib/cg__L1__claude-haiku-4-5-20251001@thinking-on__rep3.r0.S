.globl cg

cg:
    # Arguments (System V ABI): rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, [rsp+8]=work
    # Return: xmm0 = rr (as double)
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 80
    
    # Save arguments
    mov [rsp+0], rdi            # nx
    mov [rsp+8], rsi            # ny
    mov [rsp+16], rdx           # nz
    mov [rsp+24], rcx           # iters
    mov [rsp+32], r8            # b
    mov [rsp+40], r9            # x
    mov rax, [rbp+16]
    mov [rsp+48], rax           # work
    
    # Calculate n = nx*ny*nz
    mov rax, rdi
    imul rax, rsi
    imul rax, rdx
    mov [rsp+56], rax           # n
    
    # work array layout: r at [0], p at [n*8], q at [2*n*8]
    mov r12, [rsp+48]           # r12 = work base
    mov r13, rax                # r13 = n
    mov r14, rax
    shl r14, 3                  # r14 = n*8
    mov r15, r14
    shl r15, 1                  # r15 = 2*n*8
    
    # Compute A(x) into q, then r = b - A(x), p = r
    # First compute A(x) into q_base = work + 2*n*8
    mov rdi, r9                 # arg1: u (x)
    lea rsi, [r12 + r15]        # arg2: result (q_base)
    lea rdx, [rsp+0]            # arg3: nx, ny, nz
    call compute_stencil
    
    # Compute r = b - A(x): loop over grid
    xor r8d, r8d
.L_init_r:
    cmp r8, r13
    jge .L_init_r_done
    mov rax, [rsp+32]           # b
    mov rcx, [rsp+48]           # work (q_base at +2*n*8)
    movsd xmm0, [rax + r8*8]
    subsd xmm0, [rcx + r8*8 + r15]
    movsd [rcx + r8*8], xmm0    # store in r_base
    inc r8
    jmp .L_init_r
.L_init_r_done:
    
    # Copy r to p: p = r
    xor r8d, r8d
.L_init_p:
    cmp r8, r13
    jge .L_init_p_done
    mov rax, [rsp+48]
    movsd xmm0, [rax + r8*8]
    movsd [rax + r8*8 + r14], xmm0
    inc r8
    jmp .L_init_p
.L_init_p_done:
    
    # Compute rr = r.r (dot product)
    movsd xmm0, [rel .L_zero]
    xor r8d, r8d
.L_rr_loop:
    cmp r8, r13
    jge .L_rr_done
    mov rax, [rsp+48]
    movsd xmm1, [rax + r8*8]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    inc r8
    jmp .L_rr_loop
.L_rr_done:
    movsd [rsp+64], xmm0        # store rr
    
    # Main CG loop
    mov rcx, [rsp+24]           # iters
    test rcx, rcx
    jz .L_loop_done
    
.L_cg_loop:
    # Compute A(p) into q
    mov rdi, [rsp+40]           # x (temp use)
    mov rax, [rsp+48]           # work
    lea rsi, [rax + r14]        # p_base
    mov rdi, rsi
    lea rsi, [rax + r15]        # q_base (result)
    lea rdx, [rsp+0]
    call compute_stencil
    
    # Compute p.q (dot product)
    movsd xmm0, [rel .L_zero]
    xor r8d, r8d
.L_pq_loop:
    cmp r8, r13
    jge .L_pq_done
    mov rax, [rsp+48]
    movsd xmm1, [rax + r8*8 + r14]   # p[i]
    mulsd xmm1, [rax + r8*8 + r15]   # q[i]
    addsd xmm0, xmm1
    inc r8
    jmp .L_pq_loop
.L_pq_done:
    # xmm0 = p.q
    movsd xmm1, [rsp+64]        # rr
    divsd xmm1, xmm0            # alpha = rr / (p.q)
    movsd [rsp+72], xmm1        # store alpha
    
    # x += alpha*p
    xor r8d, r8d
.L_x_update:
    cmp r8, r13
    jge .L_x_update_done
    mov rax, [rsp+40]           # x
    mov rbx, [rsp+48]           # work
    movsd xmm0, [rax + r8*8]
    movsd xmm1, [rbx + r8*8 + r14]   # p[i]
    movsd xmm2, [rsp+72]             # alpha
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    movsd [rax + r8*8], xmm0
    inc r8
    jmp .L_x_update
.L_x_update_done:
    
    # r -= alpha*q
    xor r8d, r8d
.L_r_update:
    cmp r8, r13
    jge .L_r_update_done
    mov rax, [rsp+48]
    movsd xmm0, [rax + r8*8]    # r[i]
    movsd xmm1, [rax + r8*8 + r15]   # q[i]
    movsd xmm2, [rsp+72]             # alpha
    mulsd xmm1, xmm2
    subsd xmm0, xmm1
    movsd [rax + r8*8], xmm0
    inc r8
    jmp .L_r_update
.L_r_update_done:
    
    # Compute rr_new = r.r
    movsd xmm0, [rel .L_zero]
    xor r8d, r8d
.L_rr_new_loop:
    cmp r8, r13
    jge .L_rr_new_done
    mov rax, [rsp+48]
    movsd xmm1, [rax + r8*8]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    inc r8
    jmp .L_rr_new_loop
.L_rr_new_done:
    # xmm0 = rr_new
    movsd xmm1, [rsp+64]        # rr
    movsd xmm2, xmm0
    divsd xmm2, xmm1            # beta = rr_new / rr
    movsd [rsp+64], xmm0        # update rr
    
    # p = r + beta*p
    xor r8d, r8d
.L_p_update:
    cmp r8, r13
    jge .L_p_update_done
    mov rax, [rsp+48]
    movsd xmm0, [rax + r8*8]         # r[i]
    movsd xmm1, [rax + r8*8 + r14]   # p[i]
    movsd xmm3, xmm2                 # beta
    mulsd xmm1, xmm3
    addsd xmm0, xmm1
    movsd [rax + r8*8 + r14], xmm0
    inc r8
    jmp .L_p_update
.L_p_update_done:
    
    dec rcx
    jnz .L_cg_loop
    
.L_loop_done:
    movsd xmm0, [rsp+64]        # return rr
    
    add rsp, 80
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

# Stencil computation helper
# rdi = input array u
# rsi = output array (result)
# rdx = pointer to [nx, ny, nz] on stack
compute_stencil:
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    mov r12, [rdx]              # nx
    mov r13, [rdx+8]            # ny
    mov r14, [rdx+16]           # nz
    
    xor ebx, ebx                # i
.L_s_i:
    cmp ebx, r12d
    jge .L_s_i_done
    
    xor r8d, r8d                # j
.L_s_j:
    cmp r8d, r13d
    jge .L_s_j_done
    
    xor r9d, r9d                # k
.L_s_k:
    cmp r9d, r14d
    jge .L_s_k_done
    
    # idx = (i*ny + j)*nz + k
    mov eax, ebx
    imul eax, r13d
    add eax, r8d
    imul eax, r14d
    add eax, r9d
    mov r10d, eax               # r10 = idx
    
    # Compute stencil value
    movsd xmm0, [rdi + r10*8]
    mulsd xmm0, [rel .L_6]      # 6.0 * u[idx]
    
    # Subtract 6 neighbors
    # i-1
    cmp ebx, 0
    jle .L_s_skip_im1
    mov eax, ebx
    sub eax, 1
    imul eax, r13d
    add eax, r8d
    imul eax, r14d
    add eax, r9d
    movsd xmm1, [rdi + rax*8]
    subsd xmm0, xmm1
.L_s_skip_im1:
    
    # i+1
    mov eax, ebx
    add eax, 1
    cmp eax, r12d
    jge .L_s_skip_ip1
    imul eax, r13d
    add eax, r8d
    imul eax, r14d
    add eax, r9d
    movsd xmm1, [rdi + rax*8]
    subsd xmm0, xmm1
.L_s_skip_ip1:
    
    # j-1
    cmp r8d, 0
    jle .L_s_skip_jm1
    mov eax, ebx
    imul eax, r13d
    mov ecx, r8d
    sub ecx, 1
    add eax, ecx
    imul eax, r14d
    add eax, r9d
    movsd xmm1, [rdi + rax*8]
    subsd xmm0, xmm1
.L_s_skip_jm1:
    
    # j+1
    mov ecx, r8d
    add ecx, 1
    cmp ecx, r13d
    jge .L_s_skip_jp1
    mov eax, ebx
    imul eax, r13d
    add eax, ecx
    imul eax, r14d
    add eax, r9d
    movsd xmm1, [rdi + rax*8]
    subsd xmm0, xmm1
.L_s_skip_jp1:
    
    # k-1
    cmp r9d, 0
    jle .L_s_skip_km1
    mov eax, ebx
    imul eax, r13d
    add eax, r8d
    imul eax, r14d
    mov ecx, r9d
    sub ecx, 1
    add eax, ecx
    movsd xmm1, [rdi + rax*8]
    subsd xmm0, xmm1
.L_s_skip_km1:
    
    # k+1
    mov ecx, r9d
    add ecx, 1
    cmp ecx, r14d
    jge .L_s_skip_kp1
    mov eax, ebx
    imul eax, r13d
    add eax, r8d
    imul eax, r14d
    add eax, ecx
    movsd xmm1, [rdi + rax*8]
    subsd xmm0, xmm1
.L_s_skip_kp1:
    
    movsd [rsi + r10*8], xmm0
    
    inc r9d
    jmp .L_s_k
.L_s_k_done:
    inc r8d
    jmp .L_s_j
.L_s_j_done:
    inc ebx
    jmp .L_s_i
.L_s_i_done:
    
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

.align 8
.L_zero: .double 0.0
.L_6: .double 6.0
