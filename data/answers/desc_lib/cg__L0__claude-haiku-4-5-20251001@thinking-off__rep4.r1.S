.section .text
.globl cg

# x86-64 System V ABI calling convention:
# rdi = nx, rsi = ny, rdx = nz, rcx = iters
# r8 = b, r9 = x, [rsp+8] = work (after call, before our prologue)
# Return value in xmm0 (double)

cg:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 48
    
    # Parameters: rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x
    # work pointer is at [rsp + 48 + 8] (48 bytes of locals + 8 for return addr)
    mov r10, [rsp + 56]     # r10 = work
    
    # Calculate n = nx * ny * nz
    mov rax, rdi
    imul rax, rsi
    imul rax, rdx           # rax = n
    mov r11, rax            # r11 = n (saved)
    
    # Set up pointers: r = work, p = work + n, q = work + 2*n
    mov r12, r10            # r12 = r (work)
    lea r13, [r10 + rax*8]  # r13 = p (work + n*8 bytes)
    lea r14, [r10 + rax*16] # r14 = q (work + 2*n*8 bytes)
    
    # Apply to get initial q: apply(nx, ny, nz, x, q)
    mov rax, rdi            # rax = nx
    mov rsi, rsi            # rsi = ny (already there)
    mov rdx, rdx            # rdx = nz (already there)
    mov rcx, r9             # rcx = x (u parameter)
    mov r8, r14             # r8 = q (v parameter)
    call apply_impl
    
    # Initialize r and p: r[i] = b[i] - q[i], p[i] = r[i]
    xor rbx, rbx            # rbx = i
    
.L_init_loop:
    cmp rbx, r11
    jge .L_init_done
    
    movsd xmm0, [r8 + rbx*8]    # xmm0 = b[i]
    movsd xmm1, [r14 + rbx*8]   # xmm1 = q[i]
    subsd xmm0, xmm1            # xmm0 = b[i] - q[i]
    movsd [r12 + rbx*8], xmm0   # r[i] = b[i] - q[i]
    movsd [r13 + rbx*8], xmm0   # p[i] = r[i]
    
    inc rbx
    jmp .L_init_loop
    
.L_init_done:
    # Calculate rr = dot(n, r, r)
    xorpd xmm0, xmm0
    xor rbx, rbx
    
.L_dot_rr:
    cmp rbx, r11
    jge .L_dot_rr_done
    
    movsd xmm1, [r12 + rbx*8]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    
    inc rbx
    jmp .L_dot_rr
    
.L_dot_rr_done:
    movsd [rsp], xmm0       # save rr on stack at [rsp]
    
    # Main iteration loop
    xor r15, r15            # r15 = it (iteration counter)
    
.L_iter_loop:
    cmp r15, rcx
    jge .L_iter_done
    
    # apply(nx, ny, nz, p, q)
    mov rax, rdi            # rax = nx
    mov rsi, rsi            # rsi = ny
    mov rdx, rdx            # rdx = nz
    mov rcx, r13            # rcx = p (u parameter)
    mov r8, r14             # r8 = q (v parameter)
    call apply_impl
    
    # Calculate dot(n, p, q)
    xorpd xmm1, xmm1
    xor rbx, rbx
    
.L_dot_pq:
    cmp rbx, r11
    jge .L_dot_pq_done
    
    movsd xmm2, [r13 + rbx*8]
    movsd xmm3, [r14 + rbx*8]
    mulsd xmm2, xmm3
    addsd xmm1, xmm2
    
    inc rbx
    jmp .L_dot_pq
    
.L_dot_pq_done:
    # alpha = rr / dot(n, p, q)
    movsd xmm0, [rsp]       # xmm0 = rr
    divsd xmm0, xmm1        # xmm0 = alpha
    movsd [rsp + 8], xmm0   # save alpha at [rsp + 8]
    
    # Update x and r
    xor rbx, rbx
    
.L_update_xr:
    cmp rbx, r11
    jge .L_update_xr_done
    
    movsd xmm0, [r9 + rbx*8]    # xmm0 = x[i]
    movsd xmm1, [rsp + 8]       # xmm1 = alpha
    movsd xmm2, [r13 + rbx*8]   # xmm2 = p[i]
    mulsd xmm1, xmm2            # xmm1 = alpha * p[i]
    addsd xmm0, xmm1            # xmm0 = x[i] + alpha * p[i]
    movsd [r9 + rbx*8], xmm0    # x[i] += alpha * p[i]
    
    movsd xmm0, [r12 + rbx*8]   # xmm0 = r[i]
    movsd xmm1, [rsp + 8]       # xmm1 = alpha
    movsd xmm2, [r14 + rbx*8]   # xmm2 = q[i]
    mulsd xmm1, xmm2            # xmm1 = alpha * q[i]
    subsd xmm0, xmm1            # xmm0 = r[i] - alpha * q[i]
    movsd [r12 + rbx*8], xmm0   # r[i] -= alpha * q[i]
    
    inc rbx
    jmp .L_update_xr
    
.L_update_xr_done:
    # Calculate rr_new = dot(n, r, r)
    xorpd xmm0, xmm0
    xor rbx, rbx
    
.L_dot_rr_new:
    cmp rbx, r11
    jge .L_dot_rr_new_done
    
    movsd xmm1, [r12 + rbx*8]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    
    inc rbx
    jmp .L_dot_rr_new
    
.L_dot_rr_new_done:
    movsd [rsp + 16], xmm0      # save rr_new at [rsp + 16]
    
    # beta = rr_new / rr
    movsd xmm1, [rsp]           # xmm1 = rr
    divsd xmm0, xmm1            # xmm0 = beta
    movsd [rsp + 24], xmm0      # save beta at [rsp + 24]
    
    # rr = rr_new
    movsd xmm0, [rsp + 16]
    movsd [rsp], xmm0
    
    # Update p: p[i] = r[i] + beta * p[i]
    xor rbx, rbx
    
.L_update_p:
    cmp rbx, r11
    jge .L_update_p_done
    
    movsd xmm0, [r12 + rbx*8]   # xmm0 = r[i]
    movsd xmm1, [rsp + 24]      # xmm1 = beta
    movsd xmm2, [r13 + rbx*8]   # xmm2 = p[i]
    mulsd xmm1, xmm2            # xmm1 = beta * p[i]
    addsd xmm0, xmm1            # xmm0 = r[i] + beta * p[i]
    movsd [r13 + rbx*8], xmm0   # p[i] = r[i] + beta * p[i]
    
    inc rbx
    jmp .L_update_p
    
.L_update_p_done:
    inc r15
    jmp .L_iter_loop
    
.L_iter_done:
    movsd xmm0, [rsp]       # return rr in xmm0
    
    add rsp, 48
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

# Helper function: apply(long nx, long ny, long nz, const double *u, double *v)
# rax = nx, rsi = ny, rdx = nz, rcx = u, r8 = v
apply_impl:
    push rbp
    mov rbp, rsp
    push rbx
    push r9
    push r10
    push r11
    push r12
    push r13
    push r14
    sub rsp, 8
    
    mov r9, rax             # r9 = nx
    mov r10, rsi            # r10 = ny
    mov r11, rdx            # r11 = nz
    mov r12, rcx            # r12 = u
    mov r13, r8             # r13 = v
    
    # Calculate ny * nz for offset calculations
    mov rax, r10
    imul rax, r11           # rax = ny * nz
    mov [rsp], rax          # save ny*nz on stack
    
    xor r14, r14            # r14 = i
    
.L_apply_i:
    cmp r14, r9
    jge .L_apply_done
    
    xor rbx, rbx            # rbx = j
    
.L_apply_j:
    cmp rbx, r10
    jge .L_apply_j_done
    
    xor rcx, rcx            # rcx = k
    
.L_apply_k:
    cmp rcx, r11
    jge .L_apply_k_done
    
    # c = (i * ny + j) * nz + k
    mov rax, r14
    imul rax, r10
    add rax, rbx
    imul rax, r11
    add rax, rcx            # rax = c
    
    # s = 6.0 * u[c]
    movsd xmm0, [r12 + rax*8]
    mulsd xmm0, [rel const_6]
    
    # if (i > 0) s -= u[c - ny * nz]
    cmp r14, 0
    je .L_apply_k_skip_i_minus
    mov rdx, [rsp]          # rdx = ny * nz
    mov r8, rax
    sub r8, rdx
    movsd xmm1, [r12 + r8*8]
    subsd xmm0, xmm1
    
.L_apply_k_skip_i_minus:
    # if (i < nx - 1) s -= u[c + ny * nz]
    mov r8, r14
    inc r8
    cmp r8, r9
    jge .L_apply_k_skip_i_plus
    mov rdx, [rsp]          # rdx = ny * nz
    mov r8, rax
    add r8, rdx
    movsd xmm1, [r12 + r8*8]
    subsd xmm0, xmm1
    
.L_apply_k_skip_i_plus:
    # if (j > 0) s -= u[c - nz]
    cmp rbx, 0
    je .L_apply_k_skip_j_minus
    mov rdx, rax
    sub rdx, r11
    movsd xmm1, [r12 + rdx*8]
    subsd xmm0, xmm1
    
.L_apply_k_skip_j_minus:
    # if (j < ny - 1) s -= u[c + nz]
    mov r8, rbx
    inc r8
    cmp r8, r10
    jge .L_apply_k_skip_j_plus
    mov rdx, rax
    add rdx, r11
    movsd xmm1, [r12 + rdx*8]
    subsd xmm0, xmm1
    
.L_apply_k_skip_j_plus:
    # if (k > 0) s -= u[c - 1]
    cmp rcx, 0
    je .L_apply_k_skip_k_minus
    mov rdx, rax
    dec rdx
    movsd xmm1, [r12 + rdx*8]
    subsd xmm0, xmm1
    
.L_apply_k_skip_k_minus:
    # if (k < nz - 1) s -= u[c + 1]
    mov r8, rcx
    inc r8
    cmp r8, r11
    jge .L_apply_k_skip_k_plus
    mov rdx, rax
    inc rdx
    movsd xmm1, [r12 + rdx*8]
    subsd xmm0, xmm1
    
.L_apply_k_skip_k_plus:
    movsd [r13 + rax*8], xmm0
    
    inc rcx
    jmp .L_apply_k
    
.L_apply_k_done:
    inc rbx
    jmp .L_apply_j
    
.L_apply_j_done:
    inc r14
    jmp .L_apply_i
    
.L_apply_done:
    add rsp, 8
    pop r14
    pop r13
    pop r12
    pop r11
    pop r10
    pop r9
    pop rbx
    pop rbp
    ret

.section .data
const_6: .double 6.0
