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
    sub rsp, 80
    
    mov [rsp], rdi           /* nx */
    mov [rsp+8], rsi         /* ny */
    mov [rsp+16], rdx        /* nz */
    mov [rsp+24], rcx        /* iters */
    mov [rsp+32], r8         /* b */
    mov [rsp+40], r9         /* x */
    mov r10, [rbp+16]
    mov [rsp+48], r10        /* work */
    
    /* Calculate n = nx * ny * nz */
    mov rax, rdi
    imul rax, rsi
    imul rax, rdx
    mov [rsp+56], rax        /* n */
    
    /* Calculate ny*nz */
    mov rax, rsi
    imul rax, rdx
    mov [rsp+64], rax        /* ny*nz */
    
    /* Set up pointers: r11=r, r13=p, r14=q */
    mov r10, [rsp+48]        /* work base */
    mov r11, r10             /* r = work */
    mov r12, [rsp+56]
    lea r13, [r10 + r12*8]   /* p = work + n*8 */
    lea r14, [r10 + r12*8*2] /* q = work + 2*n*8 */
    
    /* First apply: apply(x, q) */
    xor r15, r15
.L_apply_i:
    cmp r15, [rsp]
    jge .L_apply_i_done
    
    xor rbx, rbx
.L_apply_j:
    cmp rbx, [rsp+8]
    jge .L_apply_j_done
    
    xor rcx, rcx
.L_apply_k:
    cmp rcx, [rsp+16]
    jge .L_apply_k_done
    
    /* Calculate index c = (i*ny + j)*nz + k */
    mov rax, r15
    imul rax, [rsp+8]
    add rax, rbx
    imul rax, [rsp+16]
    add rax, rcx
    
    /* Load x[c] and compute 6.0 * x[c] */
    mov r8, [rsp+40]
    movsd xmm0, [r8 + rax*8]
    mulsd xmm0, [rip + const_6]
    
    /* Boundary check: i > 0 */
    cmp r15, 0
    je .L_skip_im
    mov r9, rax
    sub r9, [rsp+64]
    subsd xmm0, [r8 + r9*8]
.L_skip_im:
    
    /* Boundary check: i < nx-1 */
    mov r9, r15
    inc r9
    cmp r9, [rsp]
    jge .L_skip_ip
    mov r9, rax
    add r9, [rsp+64]
    subsd xmm0, [r8 + r9*8]
.L_skip_ip:
    
    /* Boundary check: j > 0 */
    cmp rbx, 0
    je .L_skip_jm
    mov r9, rax
    sub r9, [rsp+16]
    subsd xmm0, [r8 + r9*8]
.L_skip_jm:
    
    /* Boundary check: j < ny-1 */
    mov r9, rbx
    inc r9
    cmp r9, [rsp+8]
    jge .L_skip_jp
    mov r9, rax
    add r9, [rsp+16]
    subsd xmm0, [r8 + r9*8]
.L_skip_jp:
    
    /* Boundary check: k > 0 */
    cmp rcx, 0
    je .L_skip_km
    subsd xmm0, [r8 + rax*8 - 8]
.L_skip_km:
    
    /* Boundary check: k < nz-1 */
    mov r9, rcx
    inc r9
    cmp r9, [rsp+16]
    jge .L_skip_kp
    subsd xmm0, [r8 + rax*8 + 8]
.L_skip_kp:
    
    /* Store result in q[c] */
    movsd [r14 + rax*8], xmm0
    
    inc rcx
    jmp .L_apply_k
.L_apply_k_done:
    inc rbx
    jmp .L_apply_j
.L_apply_j_done:
    inc r15
    jmp .L_apply_i
.L_apply_i_done:
    
    /* Initialize r and p: r[i] = b[i] - q[i], p[i] = r[i] */
    xor rax, rax
.L_init:
    cmp rax, [rsp+56]
    jge .L_init_done
    
    mov r8, [rsp+32]
    movsd xmm0, [r8 + rax*8]
    subsd xmm0, [r14 + rax*8]
    
    movsd [r11 + rax*8], xmm0
    movsd [r13 + rax*8], xmm0
    
    inc rax
    jmp .L_init
.L_init_done:
    
    /* Compute rr = dot(r, r) */
    xorpd xmm0, xmm0
    xor rax, rax
.L_dot_rr:
    cmp rax, [rsp+56]
    jge .L_dot_rr_done
    
    movsd xmm1, [r11 + rax*8]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    
    inc rax
    jmp .L_dot_rr
.L_dot_rr_done:
    movsd [rsp+72], xmm0
    
    /* Main CG loop */
    xor r15, r15
.L_cg_main:
    cmp r15, [rsp+24]
    jge .L_cg_done
    
    /* apply(p, q) */
    xor rbx, rbx
.L_apply2_i:
    cmp rbx, [rsp]
    jge .L_apply2_i_done
    
    xor rcx, rcx
.L_apply2_j:
    cmp rcx, [rsp+8]
    jge .L_apply2_j_done
    
    xor rdx, rdx
.L_apply2_k:
    cmp rdx, [rsp+16]
    jge .L_apply2_k_done
    
    /* Calculate index */
    mov rax, rbx
    imul rax, [rsp+8]
    add rax, rcx
    imul rax, [rsp+16]
    add rax, rdx
    
    /* Load p[c] and compute 6.0 * p[c] */
    movsd xmm0, [r13 + rax*8]
    mulsd xmm0, [rip + const_6]
    
    /* Boundary checks */
    cmp rbx, 0
    je .L_apply2_skip_im
    mov r8, rax
    sub r8, [rsp+64]
    subsd xmm0, [r13 + r8*8]
.L_apply2_skip_im:
    
    mov r8, rbx
    inc r8
    cmp r8, [rsp]
    jge .L_apply2_skip_ip
    mov r8, rax
    add r8, [rsp+64]
    subsd xmm0, [r13 + r8*8]
.L_apply2_skip_ip:
    
    cmp rcx, 0
    je .L_apply2_skip_jm
    mov r8, rax
    sub r8, [rsp+16]
    subsd xmm0, [r13 + r8*8]
.L_apply2_skip_jm:
    
    mov r8, rcx
    inc r8
    cmp r8, [rsp+8]
    jge .L_apply2_skip_jp
    mov r8, rax
    add r8, [rsp+16]
    subsd xmm0, [r13 + r8*8]
.L_apply2_skip_jp:
    
    cmp rdx, 0
    je .L_apply2_skip_km
    subsd xmm0, [r13 + rax*8 - 8]
.L_apply2_skip_km:
    
    mov r8, rdx
    inc r8
    cmp r8, [rsp+16]
    jge .L_apply2_skip_kp
    subsd xmm0, [r13 + rax*8 + 8]
.L_apply2_skip_kp:
    
    /* Store result in q[c] */
    movsd [r14 + rax*8], xmm0
    
    inc rdx
    jmp .L_apply2_k
.L_apply2_k_done:
    inc rcx
    jmp .L_apply2_j
.L_apply2_j_done:
    inc rbx
    jmp .L_apply2_i
.L_apply2_i_done:
    
    /* Compute dot(p, q) */
    xorpd xmm0, xmm0
    xor rax, rax
.L_dot_pq:
    cmp rax, [rsp+56]
    jge .L_dot_pq_done
    
    movsd xmm1, [r13 + rax*8]
    mulsd xmm1, [r14 + rax*8]
    addsd xmm0, xmm1
    
    inc rax
    jmp .L_dot_pq
.L_dot_pq_done:
    
    /* alpha = rr / dot(p, q) */
    movsd xmm1, [rsp+72]
    divsd xmm1, xmm0
    
    /* Update x and r */
    xor rax, rax
.L_update:
    cmp rax, [rsp+56]
    jge .L_update_done
    
    /* x[i] += alpha * p[i] */
    movsd xmm0, [r13 + rax*8]
    mulsd xmm0, xmm1
    mov r8, [rsp+40]
    addsd xmm0, [r8 + rax*8]
    movsd [r8 + rax*8], xmm0
    
    /* r[i] -= alpha * q[i] */
    movsd xmm0, [r14 + rax*8]
    mulsd xmm0, xmm1
    movsd xmm2, [r11 + rax*8]
    subsd xmm2, xmm0
    movsd [r11 + rax*8], xmm2
    
    inc rax
    jmp .L_update
.L_update_done:
    
    /* Compute rr_new = dot(r, r) */
    xorpd xmm0, xmm0
    xor rax, rax
.L_dot_rr_new:
    cmp rax, [rsp+56]
    jge .L_dot_rr_new_done
    
    movsd xmm2, [r11 + rax*8]
    mulsd xmm2, xmm2
    addsd xmm0, xmm2
    
    inc rax
    jmp .L_dot_rr_new
.L_dot_rr_new_done:
    
    /* Save rr_new before computing beta */
    movsd xmm3, xmm0
    
    /* beta = rr_new / rr */
    movsd xmm2, [rsp+72]
    divsd xmm0, xmm2
    
    /* rr = rr_new */
    movsd [rsp+72], xmm3
    
    /* Update p = r + beta * p */
    xor rax, rax
.L_update_p:
    cmp rax, [rsp+56]
    jge .L_update_p_done
    
    movsd xmm2, [r13 + rax*8]
    mulsd xmm2, xmm0
    addsd xmm2, [r11 + rax*8]
    movsd [r13 + rax*8], xmm2
    
    inc rax
    jmp .L_update_p
.L_update_p_done:
    
    inc r15
    jmp .L_cg_main
    
.L_cg_done:
    
    /* Return rr */
    movsd xmm0, [rsp+72]
    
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
const_6: .double 6.0
