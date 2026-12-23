.section .rodata
.align 8
const_6: .double 6.0

.section .text
.align 16
.globl cg

cg:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Parameters: rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, [rbp+16]=work
    # Save parameters in callee-saved registers
    mov r12, rdi           # r12 = nx
    mov r13, rsi           # r13 = ny
    mov r14, rdx           # r14 = nz
    mov r15, rcx           # r15 = iters
    
    mov r10, [rbp+16]      # r10 = work
    
    # Calculate n = nx * ny * nz
    mov rax, r12
    imul rax, r13
    imul rax, r14          # rax = n
    
    # Calculate ny*nz
    mov r11, r13
    imul r11, r14          # r11 = ny*nz
    
    # Stack: save b, x, n for frequent access
    sub rsp, 32
    mov [rsp], r8          # [rsp] = b
    mov [rsp+8], r9        # [rsp+8] = x
    mov [rsp+16], rax      # [rsp+16] = n
    
    # Setup pointers: r=work, p=work+n*8, q=work+2*n*8
    mov rbx, r10           # rbx = r
    lea rcx, [r10 + rax*8] # rcx = p
    lea rdx, [r10 + rax*16]# rdx = q
    
    # ===== First apply: q = apply(x) =====
    xor r8d, r8d           # i = 0
.apply_i:
    cmp r8d, r12d
    jge .apply_i_end
    xor r9d, r9d           # j = 0
.apply_j:
    cmp r9d, r13d
    jge .apply_j_end
    xor r10d, r10d         # k = 0
.apply_k:
    cmp r10d, r14d
    jge .apply_k_end
    
    # c = (i*ny + j)*nz + k
    mov eax, r8d
    imul eax, r13d
    add eax, r9d
    imul eax, r14d
    add eax, r10d          # eax = c
    
    # s = 6*u[c]
    mov r10, [rsp+8]       # r10 = x
    movsd xmm0, [r10 + rax*8]
    movsd xmm1, [rel const_6]
    mulsd xmm0, xmm1
    
    # if i > 0: s -= u[c - ny*nz]
    test r8d, r8d
    jz .sk_i_min
    mov r10, [rsp+8]
    sub rax, r11
    movsd xmm1, [r10 + rax*8]
    subsd xmm0, xmm1
    add rax, r11
.sk_i_min:
    # if i < nx-1: s -= u[c + ny*nz]
    mov r10d, r12d
    dec r10d
    cmp r8d, r10d
    jge .sk_i_max
    mov r10, [rsp+8]
    add rax, r11
    movsd xmm1, [r10 + rax*8]
    subsd xmm0, xmm1
    sub rax, r11
.sk_i_max:
    # if j > 0: s -= u[c - nz]
    test r9d, r9d
    jz .sk_j_min
    mov r10, [rsp+8]
    sub rax, r14
    movsd xmm1, [r10 + rax*8]
    subsd xmm0, xmm1
    add rax, r14
.sk_j_min:
    # if j < ny-1: s -= u[c + nz]
    mov r10d, r13d
    dec r10d
    cmp r9d, r10d
    jge .sk_j_max
    mov r10, [rsp+8]
    add rax, r14
    movsd xmm1, [r10 + rax*8]
    subsd xmm0, xmm1
    sub rax, r14
.sk_j_max:
    # if k > 0: s -= u[c - 1]
    test r10d, r10d
    jnz .sk_k_min_done
    mov r10, [rsp+8]
    lea rbx, [rax - 1]
    movsd xmm1, [r10 + rbx*8]
    subsd xmm0, xmm1
.sk_k_min_done:
    # if k < nz-1: s -= u[c + 1]
    mov r10d, r14d
    dec r10d
    cmp r10d, r10d
    jge .sk_k_max
    mov r10, [rsp+8]
    lea rbx, [rax + 1]
    movsd xmm1, [r10 + rbx*8]
    subsd xmm0, xmm1
.sk_k_max:
    movsd [rdx + rax*8], xmm0   # q[c] = s
    
    inc r10d
    jmp .apply_k
.apply_k_end:
    inc r9d
    jmp .apply_j
.apply_j_end:
    inc r8d
    jmp .apply_i
.apply_i_end:
    
    # ===== r = b - q; p = r =====
    xor rax, rax
.init:
    cmp rax, [rsp+16]
    jge .init_done
    mov r8, [rsp]
    movsd xmm0, [r8 + rax*8]
    movsd xmm1, [rdx + rax*8]
    subsd xmm0, xmm1
    movsd [rbx + rax*8], xmm0
    movsd [rcx + rax*8], xmm0
    inc rax
    jmp .init
.init_done:
    
    # ===== rr = dot(r, r) =====
    pxor xmm0, xmm0
    xor rax, rax
.dot_rr:
    cmp rax, [rsp+16]
    jge .dot_rr_done
    movsd xmm1, [rbx + rax*8]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    inc rax
    jmp .dot_rr
.dot_rr_done:
    movsd [rsp+24], xmm0   # save rr
    
    # ===== Main CG iteration =====
    xor ebx, ebx
.cg_iter:
    cmp ebx, r15d
    jge .cg_done
    
    # apply(p, q)
    xor r8d, r8d
.apply2_i:
    cmp r8d, r12d
    jge .apply2_i_end
    xor r9d, r9d
.apply2_j:
    cmp r9d, r13d
    jge .apply2_j_end
    xor r10d, r10d
.apply2_k:
    cmp r10d, r14d
    jge .apply2_k_end
    
    mov eax, r8d
    imul eax, r13d
    add eax, r9d
    imul eax, r14d
    add eax, r10d
    
    movsd xmm0, [rcx + rax*8]
    movsd xmm1, [rel const_6]
    mulsd xmm0, xmm1
    
    test r8d, r8d
    jz .sk2_i_min
    lea r10, [rax - 0]
    sub r10, r11
    movsd xmm1, [rcx + r10*8]
    subsd xmm0, xmm1
.sk2_i_min:
    mov r10d, r12d
    dec r10d
    cmp r8d, r10d
    jge .sk2_i_max
    lea r10, [rax + 0]
    add r10, r11
    movsd xmm1, [rcx + r10*8]
    subsd xmm0, xmm1
.sk2_i_max:
    test r9d, r9d
    jz .sk2_j_min
    lea r10, [rax - 0]
    sub r10, r14
    movsd xmm1, [rcx + r10*8]
    subsd xmm0, xmm1
.sk2_j_min:
    mov r10d, r13d
    dec r10d
    cmp r9d, r10d
    jge .sk2_j_max
    lea r10, [rax + 0]
    add r10, r14
    movsd xmm1, [rcx + r10*8]
    subsd xmm0, xmm1
.sk2_j_max:
    mov r10d, r10d
    test r10d, r10d
    jz .sk2_k_min
    lea r10, [rax - 1]
    movsd xmm1, [rcx + r10*8]
    subsd xmm0, xmm1
.sk2_k_min:
    mov r10d, r14d
    dec r10d
    cmp r10d, r10d
    jge .sk2_k_max
    lea r10, [rax + 1]
    movsd xmm1, [rcx + r10*8]
    subsd xmm0, xmm1
.sk2_k_max:
    movsd [rdx + rax*8], xmm0
    
    inc r10d
    jmp .apply2_k
.apply2_k_end:
    inc r9d
    jmp .apply2_j
.apply2_j_end:
    inc r8d
    jmp .apply2_i
.apply2_i_end:
    
    # alpha = rr / dot(p, q)
    pxor xmm1, xmm1
    xor rax, rax
.dot_pq:
    cmp rax, [rsp+16]
    jge .dot_pq_done
    movsd xmm2, [rcx + rax*8]
    movsd xmm3, [rdx + rax*8]
    mulsd xmm2, xmm3
    addsd xmm1, xmm2
    inc rax
    jmp .dot_pq
.dot_pq_done:
    movsd xmm0, [rsp+24]
    divsd xmm0, xmm1        # xmm0 = alpha
    
    # x += alpha*p; r -= alpha*q
    xor rax, rax
.upd:
    cmp rax, [rsp+16]
    jge .upd_done
    mov r8, [rsp+8]
    movsd xmm1, [rcx + rax*8]
    movsd xmm2, xmm0
    mulsd xmm2, xmm1
    movsd xmm3, [r8 + rax*8]
    addsd xmm3, xmm2
    movsd [r8 + rax*8], xmm3
    
    movsd xmm2, [rdx + rax*8]
    movsd xmm3, xmm0
    mulsd xmm3, xmm2
    movsd xmm2, [rbx + rax*8]
    subsd xmm2, xmm3
    movsd [rbx + rax*8], xmm2
    inc rax
    jmp .upd
.upd_done:
    
    # rr_new = dot(r, r)
    pxor xmm1, xmm1
    xor rax, rax
.dot_rr2:
    cmp rax, [rsp+16]
    jge .dot_rr2_done
    movsd xmm2, [rbx + rax*8]
    mulsd xmm2, xmm2
    addsd xmm1, xmm2
    inc rax
    jmp .dot_rr2
.dot_rr2_done:
    
    # beta = rr_new / rr
    movsd xmm0, [rsp+24]
    divsd xmm1, xmm0
    movsd xmm0, xmm1       # xmm0 = beta
    movsd [rsp+24], xmm1   # save rr_new
    
    # p = r + beta*p
    xor rax, rax
.upd_p:
    cmp rax, [rsp+16]
    jge .upd_p_done
    movsd xmm1, [rcx + rax*8]
    movsd xmm2, xmm0
    mulsd xmm2, xmm1
    movsd xmm1, [rbx + rax*8]
    addsd xmm1, xmm2
    movsd [rcx + rax*8], xmm1
    inc rax
    jmp .upd_p
.upd_p_done:
    
    inc ebx
    jmp .cg_iter
    
.cg_done:
    movsd xmm0, [rsp+24]   # return rr
    
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
