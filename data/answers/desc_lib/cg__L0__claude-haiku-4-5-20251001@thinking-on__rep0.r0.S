.section .text
.globl cg

cg:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 96
    
    # Stack allocation:
    # [rsp]: nx, [rsp+8]: ny, [rsp+16]: nz, [rsp+24]: iters
    # [rsp+32]: b, [rsp+40]: x, [rsp+48]: work, [rsp+56]: n
    # [rsp+64]: ny*nz, [rsp+72]: temp1, [rsp+80]: temp2, [rsp+88]: loop counter
    
    mov [rsp], rdi           # nx
    mov [rsp+8], rsi         # ny
    mov [rsp+16], rdx        # nz
    mov [rsp+24], rcx        # iters
    mov [rsp+32], r8         # b
    mov [rsp+40], r9         # x
    mov rax, [rbp+16]
    mov [rsp+48], rax        # work
    
    # Calculate n = nx * ny * nz
    mov rax, rdi
    imul rax, rsi
    imul rax, rdx
    mov [rsp+56], rax        # n
    mov r10, rax
    
    # Calculate ny*nz for efficient grid indexing
    mov rax, rsi
    imul rax, rdx
    mov [rsp+64], rax        # ny*nz
    
    # Set up main pointers: r12=r, r13=p, r14=q
    mov r11, [rsp+48]        # work base
    mov r12, r11             # r = work
    lea r13, [r11 + r10*8]   # p = work + n*8
    lea r14, [r11 + r10*8*2] # q = work + 2*n*8
    
    # === Apply(nx, ny, nz, x, q) ===
    xor r15, r15             # i = 0
.L_apply_i:
    cmp r15, [rsp]
    jge .L_apply_i_end
    
    xor rbx, rbx             # j = 0
.L_apply_j:
    cmp rbx, [rsp+8]
    jge .L_apply_j_end
    
    xor rcx, rcx             # k = 0
.L_apply_k:
    cmp rcx, [rsp+16]
    jge .L_apply_k_end
    
    # Calculate index: c = (i*ny + j)*nz + k
    mov rax, r15
    imul rax, [rsp+8]
    add rax, rbx
    imul rax, [rsp+16]
    add rax, rcx
    
    # s = 6.0 * u[c]
    mov r8, [rsp+40]         # x
    movsd xmm0, [r8 + rax*8]
    mulsd xmm0, qword [rel six]
    
    # if (i > 0) s -= u[c - ny*nz]
    cmp r15, 0
    jle .L_skip_i_minus
    mov r9, rax
    sub r9, [rsp+64]
    subsd xmm0, [r8 + r9*8]
.L_skip_i_minus:
    
    # if (i < nx-1) s -= u[c + ny*nz]
    mov r9, r15
    inc r9
    cmp r9, [rsp]
    jge .L_skip_i_plus
    mov r9, rax
    add r9, [rsp+64]
    subsd xmm0, [r8 + r9*8]
.L_skip_i_plus:
    
    # if (j > 0) s -= u[c - nz]
    cmp rbx, 0
    jle .L_skip_j_minus
    mov r9, rax
    sub r9, [rsp+16]
    subsd xmm0, [r8 + r9*8]
.L_skip_j_minus:
    
    # if (j < ny-1) s -= u[c + nz]
    mov r9, rbx
    inc r9
    cmp r9, [rsp+8]
    jge .L_skip_j_plus
    mov r9, rax
    add r9, [rsp+16]
    subsd xmm0, [r8 + r9*8]
.L_skip_j_plus:
    
    # if (k > 0) s -= u[c - 1]
    cmp rcx, 0
    jle .L_skip_k_minus
    subsd xmm0, [r8 + rax*8 - 8]
.L_skip_k_minus:
    
    # if (k < nz-1) s -= u[c + 1]
    mov r9, rcx
    inc r9
    cmp r9, [rsp+16]
    jge .L_skip_k_plus
    subsd xmm0, [r8 + rax*8 + 8]
.L_skip_k_plus:
    
    # q[c] = s
    mov r9, r14              # q
    movsd [r9 + rax*8], xmm0
    
    inc rcx
    jmp .L_apply_k
.L_apply_k_end:
    
    inc rbx
    jmp .L_apply_j
.L_apply_j_end:
    
    inc r15
    jmp .L_apply_i
.L_apply_i_end:
    
    # === Compute r = b - q, p = r ===
    xor rax, rax
.L_init_r_loop:
    cmp rax, [rsp+56]
    jge .L_init_r_end
    
    mov r8, [rsp+32]         # b
    mov r9, r14              # q
    movsd xmm0, [r8 + rax*8]
    subsd xmm0, [r9 + rax*8]
    
    # r[i] = b[i] - q[i]
    movsd [r12 + rax*8], xmm0
    
    # p[i] = r[i]
    movsd [r13 + rax*8], xmm0
    
    inc rax
    jmp .L_init_r_loop
.L_init_r_end:
    
    # === Compute rr = dot(n, r, r) ===
    xorpd xmm0, xmm0         # rr = 0
    xor rax, rax
.L_dot_rr_loop:
    cmp rax, [rsp+56]
    jge .L_dot_rr_end
    
    movsd xmm1, [r12 + rax*8]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    
    inc rax
    jmp .L_dot_rr_loop
.L_dot_rr_end:
    
    movsd [rsp+72], xmm0     # save rr
    
    # === Main CG loop ===
    xor qword [rsp+88], [rsp+88]  # loop counter = 0
.L_cg_loop:
    mov rax, [rsp+88]
    cmp rax, [rsp+24]
    jge .L_cg_loop_end
    
    # === Apply(nx, ny, nz, p, q) ===
    xor r15, r15             # i = 0
.L_apply2_i:
    cmp r15, [rsp]
    jge .L_apply2_i_end
    
    xor rbx, rbx             # j = 0
.L_apply2_j:
    cmp rbx, [rsp+8]
    jge .L_apply2_j_end
    
    xor rcx, rcx             # k = 0
.L_apply2_k:
    cmp rcx, [rsp+16]
    jge .L_apply2_k_end
    
    # Calculate index
    mov rax, r15
    imul rax, [rsp+8]
    add rax, rbx
    imul rax, [rsp+16]
    add rax, rcx
    
    # s = 6.0 * p[c]
    mov r8, r13              # p
    movsd xmm0, [r8 + rax*8]
    mulsd xmm0, qword [rel six]
    
    # Boundary checks same as before
    cmp r15, 0
    jle .L_apply2_skip_im
    mov r9, rax
    sub r9, [rsp+64]
    subsd xmm0, [r8 + r9*8]
.L_apply2_skip_im:
    
    mov r9, r15
    inc r9
    cmp r9, [rsp]
    jge .L_apply2_skip_ip
    mov r9, rax
    add r9, [rsp+64]
    subsd xmm0, [r8 + r9*8]
.L_apply2_skip_ip:
    
    cmp rbx, 0
    jle .L_apply2_skip_jm
    mov r9, rax
    sub r9, [rsp+16]
    subsd xmm0, [r8 + r9*8]
.L_apply2_skip_jm:
    
    mov r9, rbx
    inc r9
    cmp r9, [rsp+8]
    jge .L_apply2_skip_jp
    mov r9, rax
    add r9, [rsp+16]
    subsd xmm0, [r8 + r9*8]
.L_apply2_skip_jp:
    
    cmp rcx, 0
    jle .L_apply2_skip_km
    subsd xmm0, [r8 + rax*8 - 8]
.L_apply2_skip_km:
    
    mov r9, rcx
    inc r9
    cmp r9, [rsp+16]
    jge .L_apply2_skip_kp
    subsd xmm0, [r8 + rax*8 + 8]
.L_apply2_skip_kp:
    
    # q[c] = s
    mov r9, r14              # q
    movsd [r9 + rax*8], xmm0
    
    inc rcx
    jmp .L_apply2_k
.L_apply2_k_end:
    
    inc rbx
    jmp .L_apply2_j
.L_apply2_j_end:
    
    inc r15
    jmp .L_apply2_i
.L_apply2_i_end:
    
    # === Compute alpha = rr / dot(p, q) ===
    xorpd xmm0, xmm0         # dot_pq = 0
    xor rax, rax
.L_dot_pq_loop:
    cmp rax, [rsp+56]
    jge .L_dot_pq_end
    
    movsd xmm1, [r13 + rax*8]  # p[i]
    mulsd xmm1, [r14 + rax*8]  # q[i]
    addsd xmm0, xmm1
    
    inc rax
    jmp .L_dot_pq_loop
.L_dot_pq_end:
    
    movsd [rsp+80], xmm0     # save dot_pq
    
    # alpha = rr / dot_pq
    movsd xmm0, [rsp+72]
    divsd xmm0, [rsp+80]
    movsd [rsp+88], xmm0     # temporary: store alpha
    
    # === Update: x += alpha*p, r -= alpha*q ===
    xor rax, rax
.L_update_loop:
    cmp rax, [rsp+56]
    jge .L_update_end
    
    movsd xmm0, [rsp+88]     # alpha
    
    # x[i] += alpha * p[i]
    mov r8, [rsp+40]         # x
    movsd xmm1, [r13 + rax*8] # p[i]
    mulsd xmm1, xmm0
    addsd xmm1, [r8 + rax*8]
    movsd [r8 + rax*8], xmm1
    
    # r[i] -= alpha * q[i]
    movsd xmm1, [r14 + rax*8] # q[i]
    mulsd xmm1, xmm0
    movsd xmm2, [r12 + rax*8]
    subsd xmm2, xmm1
    movsd [r12 + rax*8], xmm2
    
    inc rax
    jmp .L_update_loop
.L_update_end:
    
    # === Compute rr_new = dot(r, r) ===
    xorpd xmm0, xmm0
    xor rax, rax
.L_dot_rr_new_loop:
    cmp rax, [rsp+56]
    jge .L_dot_rr_new_end
    
    movsd xmm1, [r12 + rax*8]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    
    inc rax
    jmp .L_dot_rr_new_loop
.L_dot_rr_new_end:
    
    # beta = rr_new / rr
    movsd xmm1, [rsp+72]     # old rr
    divsd xmm0, xmm1
    movsd [rsp+80], xmm0     # beta
    
    # Update rr
    movsd xmm0, [rsp+80]
    movsd xmm1, [rel zeros]
    ; Need to recalculate rr_new properly
    xorpd xmm0, xmm0
    xor rax, rax
.L_calc_rr_new:
    cmp rax, [rsp+56]
    jge .L_calc_rr_new_end
    movsd xmm1, [r12 + rax*8]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    inc rax
    jmp .L_calc_rr_new
.L_calc_rr_new_end:
    
    movsd [rsp+72], xmm0     # rr = rr_new
    
    # Recalculate beta = rr_new / old_rr; need old rr first
    movsd xmm1, [rsp+72]
    movsd xmm2, [rsp+80]
    xorpd xmm0, xmm0
    xor rax, rax
.L_dot_for_beta:
    cmp rax, [rsp+56]
    jge .L_dot_for_beta_end
    movsd xmm3, [r12 + rax*8]
    mulsd xmm3, xmm3
    addsd xmm0, xmm3
    inc rax
    jmp .L_dot_for_beta
.L_dot_for_beta_end:
    
    movsd xmm0, [rsp+72]     # rr_new
    divsd xmm0, xmm2         # divide by old rr in xmm2 (which was in xmm80)
    movsd [rsp+80], xmm0     # beta
    
    # === Update p = r + beta*p ===
    xor rax, rax
.L_update_p_loop:
    cmp rax, [rsp+56]
    jge .L_update_p_end
    
    movsd xmm0, [rsp+80]     # beta
    movsd xmm1, [r13 + rax*8] # p[i]
    mulsd xmm1, xmm0
    addsd xmm1, [r12 + rax*8] # r[i]
    movsd [r13 + rax*8], xmm1
    
    inc rax
    jmp .L_update_p_loop
.L_update_p_end:
    
    inc qword [rsp+88]
    jmp .L_cg_loop
    
.L_cg_loop_end:
    
    # Return rr
    movsd xmm0, [rsp+72]
    
    add rsp, 96
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.section .rodata
.align 8
six: .double 6.0
zeros: .double 0.0
