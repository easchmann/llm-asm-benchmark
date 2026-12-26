.globl mm3
mm3:
    # Arguments in registers and stack:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # Stack (after call): [rsp+8]=A, [rsp+16]=B, [rsp+24]=F, [rsp+32]=C, [rsp+40]=D, [rsp+48]=G
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # After 5 pushes (40 bytes), stack layout:
    # [rsp+40] = return address
    # [rsp+48] = A
    # [rsp+56] = B
    # [rsp+64] = F
    # [rsp+72] = C
    # [rsp+80] = D
    # [rsp+88] = G
    
    # ===== Compute E = A * B =====
    xor %r10, %r10              # i = 0
.Le_i_loop:
    cmp %rdi, %r10              # i < ni?
    jge .Le_i_done
    
    xor %r11, %r11              # j = 0
.Le_j_loop:
    cmp %rsi, %r11              # j < nj?
    jge .Le_j_done
    
    # E[i*nj + j] = 0.0
    mov %r10, %rax
    imul %rsi, %rax             # rax = i*nj
    add %r11, %rax              # rax = i*nj + j
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r9, %rax, 8)
    
    xor %rbx, %rbx              # k = 0
.Le_k_loop:
    cmp %rdx, %rbx              # k < nk?
    jge .Le_k_done
    
    # Load A[i*nk + k]
    mov %r10, %rax
    imul %rdx, %rax
    add %rbx, %rax
    mov 48(%rsp), %r13
    movsd (%r13, %rax, 8), %xmm0
    
    # Load B[k*nj + j]
    mov %rbx, %rax
    imul %rsi, %rax
    add %r11, %rax
    mov 56(%rsp), %r14
    movsd (%r14, %rax, 8), %xmm1
    
    # Multiply and accumulate
    mulsd %xmm1, %xmm0
    mov %r10, %rax
    imul %rsi, %rax
    add %r11, %rax
    movsd (%r9, %rax, 8), %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, (%r9, %rax, 8)
    
    inc %rbx
    jmp .Le_k_loop
.Le_k_done:
    inc %r11
    jmp .Le_j_loop
.Le_j_done:
    inc %r10
    jmp .Le_i_loop
.Le_i_done:
    
    # ===== Compute F = C * D =====
    xor %r10, %r10              # i = 0
.Lf_i_loop:
    cmp %rsi, %r10              # i < nj?
    jge .Lf_i_done
    
    xor %r11, %r11              # j = 0
.Lf_j_loop:
    cmp %rcx, %r11              # j < nl?
    jge .Lf_j_done
    
    # F[i*nl + j] = 0.0
    mov %r10, %rax
    imul %rcx, %rax
    add %r11, %rax
    mov 64(%rsp), %r15
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r15, %rax, 8)
    
    xor %rbx, %rbx              # k = 0
.Lf_k_loop:
    cmp %r8, %rbx               # k < nm?
    jge .Lf_k_done
    
    # Load C[i*nm + k]
    mov %r10, %rax
    imul %r8, %rax
    add %rbx, %rax
    mov 72(%rsp), %r13
    movsd (%r13, %rax, 8), %xmm0
    
    # Load D[k*nl + j]
    mov %rbx, %rax
    imul %rcx, %rax
    add %r11, %rax
    mov 80(%rsp), %r14
    movsd (%r14, %rax, 8), %xmm1
    
    # Multiply and accumulate
    mulsd %xmm1, %xmm0
    mov %r10, %rax
    imul %rcx, %rax
    add %r11, %rax
    mov 64(%rsp), %r15
    movsd (%r15, %rax, 8), %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, (%r15, %rax, 8)
    
    inc %rbx
    jmp .Lf_k_loop
.Lf_k_done:
    inc %r11
    jmp .Lf_j_loop
.Lf_j_done:
    inc %r10
    jmp .Lf_i_loop
.Lf_i_done:
    
    # ===== Compute G = E * F =====
    xor %r10, %r10              # i = 0
.Lg_i_loop:
    cmp %rdi, %r10              # i < ni?
    jge .Lg_i_done
    
    xor %r11, %r11              # j = 0
.Lg_j_loop:
    cmp %rcx, %r11              # j < nl?
    jge .Lg_j_done
    
    # G[i*nl + j] = 0.0
    mov %r10, %rax
    imul %rcx, %rax
    add %r11, %rax
    mov 88(%rsp), %r12
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r12, %rax, 8)
    
    xor %rbx, %rbx              # k = 0
.Lg_k_loop:
    cmp %rsi, %rbx              # k < nj?
    jge .Lg_k_done
    
    # Load E[i*nj + k]
    mov %r10, %rax
    imul %rsi, %rax
    add %rbx, %rax
    movsd (%r9, %rax, 8), %xmm0
    
    # Load F[k*nl + j]
    mov %rbx, %rax
    imul %rcx, %rax
    add %r11, %rax
    mov 64(%rsp), %r15
    movsd (%r15, %rax, 8), %xmm1
    
    # Multiply and accumulate
    mulsd %xmm1, %xmm0
    mov %r10, %rax
    imul %rcx, %rax
    add %r11, %rax
    mov 88(%rsp), %r12
    movsd (%r12, %rax, 8), %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, (%r12, %rax, 8)
    
    inc %rbx
    jmp .Lg_k_loop
.Lg_k_done:
    inc %r11
    jmp .Lg_j_loop
.Lg_j_done:
    inc %r10
    jmp .Lg_i_loop
.Lg_i_done:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
