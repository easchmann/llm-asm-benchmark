.globl cg
.text
cg:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 96
    
    # Save parameters: nx, ny, nz, iters, b, x, work
    mov [rsp+0], rdi      # nx
    mov [rsp+8], rsi      # ny
    mov [rsp+16], rdx     # nz
    mov [rsp+24], rcx     # iters
    mov [rsp+32], r8      # b
    mov [rsp+40], r9      # x
    mov rax, [rbp+16]
    mov [rsp+48], rax     # work
    
    # Calculate n = nx * ny * nz
    mov rax, rdi
    imul rax, rsi
    imul rax, rdx
    mov [rsp+56], rax     # n
    
    # Setup array pointers
    # r = work, p = work+n*8, q = work+2n*8
    mov rbx, [rsp+48]     # work
    mov r12, rax          # r12 = n (as count)
    mov r13, rbx          # r13 = r = work
    lea r14, [rbx+rax*8]  # r14 = p = work + n*8
    lea r15, [r14+rax*8]  # r15 = q = p + n*8
    
    # Call apply(nx, ny, nz, x, q)
    mov rdi, [rsp+0]      # nx
    mov rsi, [rsp+8]      # ny
    mov rdx, [rsp+16]     # nz
    mov rcx, [rsp+40]     # x
    mov r8, r15           # q
    push r12
    push r13
    push r14
    push r15
    call apply_impl
    pop r15
    pop r14
    pop r13
    pop r12
    
    # Initialize: r[i] = b[i] - q[i], p[i] = r[i]
    xor rax, rax
    mov rcx, r12
.init_loop:
    cmp rax, rcx
    jge .init_done
    mov rsi, [rsp+32]     # b
    movsd xmm0, [rsi+rax*8]
    movsd xmm1, [r15+rax*8]
    subsd xmm0, xmm1
    movsd [r13+rax*8], xmm0
    movsd [r14+rax*8], xmm0
    inc rax
    jmp .init_loop
.init_done:
    
    # Calculate rr = dot(n, r, r)
    mov rdi, r12
    mov rsi, r13
    mov rdx, r13
    push r12
    push r13
    push r14
    push r15
    call dot_impl
    pop r15
    pop r14
    pop r13
    pop r12
    movsd [rsp+64], xmm0
    
    # Main iteration loop
    xor r8, r8            # it = 0
.iter_loop:
    cmp r8, [rsp+24]
    jge .iter_done
    
    # apply(nx, ny, nz, p, q)
    mov rdi, [rsp+0]      # nx
    mov rsi, [rsp+8]      # ny
    mov rdx, [rsp+16]     # nz
    mov rcx, r14          # p
    mov r9, r15           # q (use r9 since r8 is iterator)
    push r8
    push r12
    push r13
    push r14
    push r15
    mov r8, r9
    call apply_impl
    pop r15
    pop r14
    pop r13
    pop r12
    pop r8
    
    # Calculate alpha = rr / dot(n, p, q)
    mov rdi, r12
    mov rsi, r14
    mov rdx, r15
    push r8
    push r12
    push r13
    push r14
    push r15
    call dot_impl
    pop r15
    pop r14
    pop r13
    pop r12
    pop r8
    movsd xmm1, xmm0
    movsd xmm0, [rsp+64]
    divsd xmm0, xmm1
    movsd [rsp+72], xmm0
    
    # Update: x[i] += alpha*p[i], r[i] -= alpha*q[i]
    xor rax, rax
.update_loop:
    cmp rax, r12
    jge .update_done
    movsd xmm0, [rsp+72]
    movsd xmm1, [r14+rax*8]
    mulsd xmm0, xmm1
    mov rsi, [rsp+40]
    movsd xmm2, [rsi+rax*8]
    addsd xmm2, xmm0
    movsd [rsi+rax*8], xmm2
    
    movsd xmm0, [rsp+72]
    movsd xmm1, [r15+rax*8]
    mulsd xmm0, xmm1
    movsd xmm2, [r13+rax*8]
    subsd xmm2, xmm0
    movsd [r13+rax*8], xmm2
    inc rax
    jmp .update_loop
.update_done:
    
    # Calculate rr_new = dot(n, r, r)
    mov rdi, r12
    mov rsi, r13
    mov rdx, r13
    push r8
    push r12
    push r13
    push r14
    push r15
    call dot_impl
    pop r15
    pop r14
    pop r13
    pop r12
    pop r8
    movsd [rsp+80], xmm0
    
    # Calculate beta = rr_new / rr
    movsd xmm1, [rsp+64]
    movsd xmm0, [rsp+80]
    movsd [rsp+64], xmm0
    divsd xmm0, xmm1
    movsd [rsp+88], xmm0
    
    # Update p: p[i] = r[i] + beta*p[i]
    xor rax, rax
.beta_loop:
    cmp rax, r12
    jge .beta_done
    movsd xmm0, [rsp+88]
    movsd xmm1, [r14+rax*8]
    mulsd xmm0, xmm1
    movsd xmm2, [r13+rax*8]
    addsd xmm2, xmm0
    movsd [r14+rax*8], xmm2
    inc rax
    jmp .beta_loop
.beta_done:
    
    inc r8
    jmp .iter_loop
.iter_done:
    
    # Return rr
    movsd xmm0, [rsp+64]
    
    add rsp, 96
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

apply_impl:
    # rdi=nx, rsi=ny, rdx=nz, rcx=u, r8=v
    push rbx
    push r9
    push r10
    push r11
    sub rsp, 24
    
    mov r9, rdi           # r9 = nx
    mov r10, rsi          # r10 = ny
    mov r11, rdx          # r11 = nz
    mov rbx, rcx          # rbx = u
    # r8 = v (already set)
    
    xor rax, rax          # i = 0
.apply_i_loop:
    cmp rax, r9
    jge .apply_i_done
    
    xor rcx, rcx          # j = 0
.apply_j_loop:
    cmp rcx, r10
    jge .apply_j_done
    
    xor rdx, rdx          # k = 0
.apply_k_loop:
    cmp rdx, r11
    jge .apply_k_done
    
    # c = (i*ny + j)*nz + k
    mov r12, rax
    imul r12, r10
    add r12, rcx
    imul r12, r11
    add r12, rdx
    
    # s = 6.0 * u[c]
    movsd xmm0, [rbx+r12*8]
    mulsd xmm0, [rel const_6]
    
    # if (i > 0) s -= u[c - ny*nz]
    cmp rax, 0
    jle .apply_skip_i_minus
    mov r13, r10
    imul r13, r11
    mov r14, r12
    sub r14, r13
    movsd xmm1, [rbx+r14*8]
    subsd xmm0, xmm1
.apply_skip_i_minus:
    
    # if (i < nx-1) s -= u[c + ny*nz]
    mov r13, rax
    inc r13
    cmp r13, r9
    jge .apply_skip_i_plus
    mov r13, r10
    imul r13, r11
    mov r14, r12
    add r14, r13
    movsd xmm1, [rbx+r14*8]
    subsd xmm0, xmm1
.apply_skip_i_plus:
    
    # if (j > 0) s -= u[c - nz]
    cmp rcx, 0
    jle .apply_skip_j_minus
    mov r13, r12
    sub r13, r11
    movsd xmm1, [rbx+r13*8]
    subsd xmm0, xmm1
.apply_skip_j_minus:
    
    # if (j < ny-1) s -= u[c + nz]
    mov r13, rcx
    inc r13
    cmp r13, r10
    jge .apply_skip_j_plus
    mov r13, r12
    add r13, r11
    movsd xmm1, [rbx+r13*8]
    subsd xmm0, xmm1
.apply_skip_j_plus:
    
    # if (k > 0) s -= u[c - 1]
    cmp rdx, 0
    jle .apply_skip_k_minus
    mov r13, r12
    dec r13
    movsd xmm1, [rbx+r13*8]
    subsd xmm0, xmm1
.apply_skip_k_minus:
    
    # if (k < nz-1) s -= u[c + 1]
    mov r13, rdx
    inc r13
    cmp r13, r11
    jge .apply_skip_k_plus
    mov r13, r12
    inc r13
    movsd xmm1, [rbx+r13*8]
    subsd xmm0, xmm1
.apply_skip_k_plus:
    
    # v[c] = s
    movsd [r8+r12*8], xmm0
    
    inc rdx
    jmp .apply_k_loop
.apply_k_done:
    inc rcx
    jmp .apply_j_loop
.apply_j_done:
    inc rax
    jmp .apply_i_loop
.apply_i_done:
    
    add rsp, 24
    pop r11
    pop r10
    pop r9
    pop rbx
    ret

dot_impl:
    # rdi=n, rsi=a, rdx=b
    xorpd xmm0, xmm0
    xor rax, rax
.dot_loop:
    cmp rax, rdi
    jge .dot_done
    movsd xmm1, [rsi+rax*8]
    movsd xmm2, [rdx+rax*8]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    inc rax
    jmp .dot_loop
.dot_done:
    ret

.data
const_6: .double 6.0
