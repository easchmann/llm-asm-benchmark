.globl mm3
mm3:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Arguments (in registers for first 6, on stack for remainder):
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = nl
    # r8 = nm
    # r9 = E pointer
    # [rsp+48] = A pointer
    # [rsp+56] = B pointer
    # [rsp+64] = F pointer
    # [rsp+72] = C pointer
    # [rsp+80] = D pointer
    # [rsp+88] = G pointer
    
    # First loop: compute E = A * B
    xorq %rax, %rax       # i = 0
.L_E_i_loop:
    cmpq %rdi, %rax       # i < ni?
    jge .L_E_done
    
    xorq %rbx, %rbx       # j = 0
.L_E_j_loop:
    cmpq %rsi, %rbx       # j < nj?
    jge .L_E_j_done
    
    pxor %xmm0, %xmm0     # sum = 0.0
    xorq %r10, %r10       # k = 0
.L_E_k_loop:
    cmpq %rdx, %r10       # k < nk?
    jge .L_E_k_done
    
    # A[i*nk + k]
    movq %rax, %r11
    imulq %rdx, %r11
    addq %r10, %r11
    movq 48(%rsp), %r12
    movsd (%r12,%r11,8), %xmm1
    
    # B[k*nj + j]
    movq %r10, %r13
    imulq %rsi, %r13
    addq %rbx, %r13
    movq 56(%rsp), %r14
    movsd (%r14,%r13,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r10
    jmp .L_E_k_loop
    
.L_E_k_done:
    # E[i*nj + j] = sum
    movq %rax, %r11
    imulq %rsi, %r11
    addq %rbx, %r11
    movsd %xmm0, (%r9,%r11,8)
    
    incq %rbx
    jmp .L_E_j_loop
    
.L_E_j_done:
    incq %rax
    jmp .L_E_i_loop
    
.L_E_done:
    
    # Second loop: compute F = C * D
    xorq %rax, %rax       # i = 0
.L_F_i_loop:
    cmpq %rsi, %rax       # i < nj?
    jge .L_F_done
    
    xorq %rbx, %rbx       # j = 0
.L_F_j_loop:
    cmpq %rcx, %rbx       # j < nl?
    jge .L_F_j_done
    
    pxor %xmm0, %xmm0     # sum = 0.0
    xorq %r10, %r10       # k = 0
.L_F_k_loop:
    cmpq %r8, %r10        # k < nm?
    jge .L_F_k_done
    
    # C[i*nm + k]
    movq %rax, %r11
    imulq %r8, %r11
    addq %r10, %r11
    movq 72(%rsp), %r12
    movsd (%r12,%r11,8), %xmm1
    
    # D[k*nl + j]
    movq %r10, %r13
    imulq %rcx, %r13
    addq %rbx, %r13
    movq 80(%rsp), %r14
    movsd (%r14,%r13,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r10
    jmp .L_F_k_loop
    
.L_F_k_done:
    # F[i*nl + j] = sum
    movq %rax, %r11
    imulq %rcx, %r11
    addq %rbx, %r11
    movq 64(%rsp), %r12
    movsd %xmm0, (%r12,%r11,8)
    
    incq %rbx
    jmp .L_F_j_loop
    
.L_F_j_done:
    incq %rax
    jmp .L_F_i_loop
    
.L_F_done:
    
    # Third loop: compute G = E * F
    xorq %rax, %rax       # i = 0
.L_G_i_loop:
    cmpq %rdi, %rax       # i < ni?
    jge .L_G_done
    
    xorq %rbx, %rbx       # j = 0
.L_G_j_loop:
    cmpq %rcx, %rbx       # j < nl?
    jge .L_G_j_done
    
    pxor %xmm0, %xmm0     # sum = 0.0
    xorq %r10, %r10       # k = 0
.L_G_k_loop:
    cmpq %rsi, %r10       # k < nj?
    jge .L_G_k_done
    
    # E[i*nj + k]
    movq %rax, %r11
    imulq %rsi, %r11
    addq %r10, %r11
    movsd (%r9,%r11,8), %xmm1
    
    # F[k*nl + j]
    movq %r10, %r13
    imulq %rcx, %r13
    addq %rbx, %r13
    movq 64(%rsp), %r12
    movsd (%r12,%r13,8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r10
    jmp .L_G_k_loop
    
.L_G_k_done:
    # G[i*nl + j] = sum
    movq %rax, %r11
    imulq %rcx, %r11
    addq %rbx, %r11
    movq 88(%rsp), %r12
    movsd %xmm0, (%r12,%r11,8)
    
    incq %rbx
    jmp .L_G_j_loop
    
.L_G_j_done:
    incq %rax
    jmp .L_G_i_loop
    
.L_G_done:
    
    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
