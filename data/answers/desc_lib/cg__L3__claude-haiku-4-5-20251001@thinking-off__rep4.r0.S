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

    mov r12, rdi           # r12 = nx
    mov r13, rsi           # r13 = ny
    mov r14, rdx           # r14 = nz
    mov r15, rcx           # r15 = iters
    mov rbx, r8            # rbx = b
    mov r8, r9             # r8 = x
    mov r9, [rbp+16]       # r9 = work

    # Calculate n = nx * ny * nz
    mov rax, r12
    imul rax, r13
    imul rax, r14
    mov [rsp], rax         # [rsp] = n

    # Setup pointers
    lea r10, [r9 + rax*8]  # r10 = p
    lea r11, [r10 + rax*8] # r11 = temp

    # Initialize: r = b - A*x
    mov [rsp+8], r8        # Save x
    mov [rsp+16], rbx      # Save b
    mov rdi, r8            # x_in
    mov rsi, r9            # result
    mov [rsp+24], r9
    call apply_laplacian   # Compute A*x into r9

    # r = b - A*x
    mov rax, [rsp]
    mov rbx, [rsp+16]
    xor rcx, rcx
.init_r_loop:
    cmp rcx, rax
    jge .init_r_done
    movsd xmm0, [rbx + rcx*8]
    movsd xmm1, [r9 + rcx*8]
    subsd xmm0, xmm1
    movsd [r9 + rcx*8], xmm0
    inc rcx
    jmp .init_r_loop

.init_r_done:
    # p = r
    mov rax, [rsp]
    xor rcx, rcx
.init_p_loop:
    cmp rcx, rax
    jge .init_p_done
    movsd xmm0, [r9 + rcx*8]
    movsd [r10 + rcx*8], xmm0
    inc rcx
    jmp .init_p_loop

.init_p_done:
    # Main CG iteration loop
    xor rbx, rbx           # iteration counter

.cg_loop:
    cmp rbx, r15
    jge .cg_done

    # Compute rr = r . r
    xorpd xmm0, xmm0
    mov rax, [rsp]
    xor rcx, rcx
.compute_rr:
    cmp rcx, rax
    jge .rr_computed
    movsd xmm1, [r9 + rcx*8]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    inc rcx
    jmp .compute_rr

.rr_computed:
    movsd [rsp+32], xmm0   # Save rr

    # Compute A*p
    mov rdi, r10           # x_in = p
    mov rsi, r11           # result = temp
    call apply_laplacian

    # Compute pAp = p . (A*p)
    xorpd xmm0, xmm0
    mov rax, [rsp]
    xor rcx, rcx
.compute_pAp:
    cmp rcx, rax
    jge .pAp_computed
    movsd xmm1, [r10 + rcx*8]
    movsd xmm2, [r11 + rcx*8]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    inc rcx
    jmp .compute_pAp

.pAp_computed:
    movsd [rsp+40], xmm0   # Save pAp

    # Compute alpha = rr / pAp
    movsd xmm0, [rsp+32]
    divsd xmm0, [rsp+40]
    movsd [rsp+48], xmm0   # Save alpha

    # Update x: x = x + alpha * p
    mov r8, [rsp+8]
    mov rax, [rsp]
    xor rcx, rcx
.update_x_loop:
    cmp rcx, rax
    jge .x_updated
    movsd xmm0, [r8 + rcx*8]
    movsd xmm1, [r10 + rcx*8]
    movsd xmm2, [rsp+48]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    movsd [r8 + rcx*8], xmm0
    inc rcx
    jmp .update_x_loop

.x_updated:
    # Update r: r = r - alpha * (A*p)
    mov rax, [rsp]
    xor rcx, rcx
.update_r_loop:
    cmp rcx, rax
    jge .r_updated
    movsd xmm0, [r9 + rcx*8]
    movsd xmm1, [r11 + rcx*8]
    movsd xmm2, [rsp+48]
    mulsd xmm1, xmm2
    subsd xmm0, xmm1
    movsd [r9 + rcx*8], xmm0
    inc rcx
    jmp .update_r_loop

.r_updated:
    # Compute new rr = r . r
    xorpd xmm0, xmm0
    mov rax, [rsp]
    xor rcx, rcx
.compute_new_rr:
    cmp rcx, rax
    jge .new_rr_computed
    movsd xmm1, [r9 + rcx*8]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    inc rcx
    jmp .compute_new_rr

.new_rr_computed:
    movsd [rsp+56], xmm0   # Save new rr

    # Compute beta = new_rr / old_rr
    movsd xmm0, [rsp+56]
    divsd xmm0, [rsp+32]
    movsd [rsp+64], xmm0   # Save beta

    # Update p: p = r + beta * p
    mov rax, [rsp]
    xor rcx, rcx
.update_p_loop:
    cmp rcx, rax
    jge .p_updated
    movsd xmm0, [r9 + rcx*8]
    movsd xmm1, [r10 + rcx*8]
    movsd xmm2, [rsp+64]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    movsd [r10 + rcx*8], xmm0
    inc rcx
    jmp .update_p_loop

.p_updated:
    inc rbx
    jmp .cg_loop

.cg_done:
    # Compute final r.r
    xorpd xmm0, xmm0
    mov rax, [rsp]
    xor rcx, rcx
.final_rr_loop:
    cmp rcx, rax
    jge .final_rr_done
    movsd xmm1, [r9 + rcx*8]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    inc rcx
    jmp .final_rr_loop

.final_rr_done:
    add rsp, 96
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

# apply_laplacian: Apply 3D 7-point Laplacian
# Input: rdi = input vector (size n), rsi = output vector (size n)
# Uses: r12 = nx, r13 = ny, r14 = nz, [rsp] = n
apply_laplacian:
    push rbp
    mov rbp, rsp
    push rbx
    push r8
    push r9
    push r10

    mov rax, [rsp+40]      # n
    xor r8, r8             # i = 0
.lap_i:
    cmp r8, r12
    jge .lap_done

    xor r9, r9             # j = 0
.lap_j:
    cmp r9, r13
    jge .lap_i_next

    xor r10, r10           # k = 0
.lap_k:
    cmp r10, r14
    jge .lap_j_next

    # Calculate index: (i*ny + j)*nz + k
    mov rbx, r8
    imul rbx, r13
    add rbx, r9
    imul rbx, r14
    add rbx, r10

    # Load center value and multiply by 6
    movsd xmm0, [rdi + rbx*8]
    mulsd xmm0, [rel const_6]

    # Subtract neighbors (if they exist)
    # -u(i-1,j,k)
    cmp r8, 0
    je .skip_im
    mov rax, r8
    dec rax
    imul rax, r13
    add rax, r9
    imul rax, r14
    add rax, r10
    movsd xmm1, [rdi + rax*8]
    subsd xmm0, xmm1
.skip_im:

    # -u(i+1,j,k)
    mov rax, r8
    inc rax
    cmp rax, r12
    jge .skip_ip
    imul rax, r13
    add rax, r9
    imul rax, r14
    add rax, r10
    movsd xmm1, [rdi + rax*8]
    subsd xmm0, xmm1
.skip_ip:

    # -u(i,j-1,k)
    cmp r9, 0
    je .skip_jm
    mov rax, r8
    imul rax, r13
    mov rcx, r9
    dec rcx
    add rax, rcx
    imul rax, r14
    add rax, r10
    movsd xmm1, [rdi + rax*8]
    subsd xmm0, xmm1
.skip_jm:

    # -u(i,j+1,k)
    mov rax, r9
    inc rax
    cmp rax, r13
    jge .skip_jp
    mov rax, r8
    imul rax, r13
    mov rcx, r9
    inc rcx
    add rax, rcx
    imul rax, r14
    add rax, r10
    movsd xmm1, [rdi + rax*8]
    subsd xmm0, xmm1
.skip_jp:

    # -u(i,j,k-1)
    cmp r10, 0
    je .skip_km
    mov rax, r8
    imul rax, r13
    add rax, r9
    imul rax, r14
    mov rcx, r10
    dec rcx
    add rax, rcx
    movsd xmm1, [rdi + rax*8]
    subsd xmm0, xmm1
.skip_km:

    # -u(i,j,k+1)
    mov rax, r10
    inc rax
    cmp rax, r14
    jge .skip_kp
    mov rax, r8
    imul rax, r13
    add rax, r9
    imul rax, r14
    mov rcx, r10
    inc rcx
    add rax, rcx
    movsd xmm1, [rdi + rax*8]
    subsd xmm0, xmm1
.skip_kp:

    # Store result
    mov rax, r8
    imul rax, r13
    add rax, r9
    imul rax, r14
    add rax, r10
    movsd [rsi + rax*8], xmm0

    inc r10
    jmp .lap_k

.lap_j_next:
    inc r9
    jmp .lap_j

.lap_i_next:
    inc r8
    jmp .lap_i

.lap_done:
    pop r10
    pop r9
    pop r8
    pop rbx
    pop rbp
    ret

.section .data
.align 8
const_6: .double 6.0
