.globl mm3
.type mm3, @function
mm3:
    push %rbp
    mov %rsp, %rbp
    sub $64, %rsp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Store parameters on stack for safekeeping
    mov %rdi, -8(%rbp)   # ni
    mov %rsi, -16(%rbp)  # nj
    mov %rdx, -24(%rbp)  # nk
    mov %rcx, -32(%rbp)  # nl
    mov %r8, -40(%rbp)   # nm
    mov %r9, -48(%rbp)   # E pointer
    
    # Load array pointers from stack arguments
    mov 16(%rbp), %r12   # A
    mov 24(%rbp), %r13   # B
    mov 32(%rbp), %r14   # F
    mov 40(%rbp), %r15   # C
    mov 48(%rbp), %rbx   # D
    mov 56(%rbp), %r10   # G
    
    # === Matrix Multiply 1: E = A * B ===
    # E[i*nj+j] = sum_k A[i*nk+k] * B[k*nj+j]
    xor %r11, %r11       # i counter
.loop_e_i:
    cmp -8(%rbp), %r11
    jge .done_e
    
    xor %rcx, %rcx       # j counter
.loop_e_j:
    cmp -16(%rbp), %rcx
    jge .loop_e_i_inc
    
    # Compute index for E: i * nj + j
    mov %r11, %rax
    imul -16(%rbp), %rax
    add %rcx, %rax
    
    xorpd %xmm0, %xmm0   # accumulator = 0
    xor %rdx, %rdx       # k counter
    
.loop_e_k:
    cmp -24(%rbp), %rdx
    jge .store_e
    
    # Compute A index: i * nk + k
    mov %r11, %rsi
    imul -24(%rbp), %rsi
    add %rdx, %rsi
    
    # Compute B index: k * nj + j
    mov %rdx, %rdi
    imul -16(%rbp), %rdi
    add %rcx, %rdi
    
    # Load and multiply
    movsd (%r12, %rsi, 8), %xmm1
    movsd (%r13, %rdi, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rdx
    jmp .loop_e_k
    
.store_e:
    # Store in E[i*nj+j]
    mov -48(%rbp), %r9
    movsd %xmm0, (%r9, %rax, 8)
    
    inc %rcx
    jmp .loop_e_j
    
.loop_e_i_inc:
    inc %r11
    jmp .loop_e_i
    
.done_e:
    # === Matrix Multiply 2: F = C * D ===
    # F[i*nl+j] = sum_k C[i*nm+k] * D[k*nl+j]
    xor %r11, %r11       # i counter
.loop_f_i:
    cmp -16(%rbp), %r11
    jge .done_f
    
    xor %rcx, %rcx       # j counter
.loop_f_j:
    cmp -32(%rbp), %rcx
    jge .loop_f_i_inc
    
    # Compute index for F: i * nl + j
    mov %r11, %rax
    imul -32(%rbp), %rax
    add %rcx, %rax
    
    xorpd %xmm0, %xmm0   # accumulator = 0
    xor %rdx, %rdx       # k counter
    
.loop_f_k:
    cmp -40(%rbp), %rdx
    jge .store_f
    
    # Compute C index: i * nm + k
    mov %r11, %rsi
    imul -40(%rbp), %rsi
    add %rdx, %rsi
    
    # Compute D index: k * nl + j
    mov %rdx, %rdi
    imul -32(%rbp), %rdi
    add %rcx, %rdi
    
    # Load and multiply
    movsd (%r15, %rsi, 8), %xmm1
    movsd (%rbx, %rdi, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rdx
    jmp .loop_f_k
    
.store_f:
    # Store in F[i*nl+j]
    movsd %xmm0, (%r14, %rax, 8)
    
    inc %rcx
    jmp .loop_f_j
    
.loop_f_i_inc:
    inc %r11
    jmp .loop_f_i
    
.done_f:
    # === Matrix Multiply 3: G = E * F ===
    # G[i*nl+j] = sum_k E[i*nj+k] * F[k*nl+j]
    xor %r11, %r11       # i counter
.loop_g_i:
    cmp -8(%rbp), %r11
    jge .done_g
    
    xor %rcx, %rcx       # j counter
.loop_g_j:
    cmp -32(%rbp), %rcx
    jge .loop_g_i_inc
    
    # Compute index for G: i * nl + j
    mov %r11, %rax
    imul -32(%rbp), %rax
    add %rcx, %rax
    
    xorpd %xmm0, %xmm0   # accumulator = 0
    xor %rdx, %rdx       # k counter
    
.loop_g_k:
    cmp -16(%rbp), %rdx
    jge .store_g
    
    # Compute E index: i * nj + k
    mov %r11, %rsi
    imul -16(%rbp), %rsi
    add %rdx, %rsi
    
    # Compute F index: k * nl + j
    mov %rdx, %rdi
    imul -32(%rbp), %rdi
    add %rcx, %rdi
    
    # Load and multiply
    mov -48(%rbp), %r9
    movsd (%r9, %rsi, 8), %xmm1
    movsd (%r14, %rdi, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rdx
    jmp .loop_g_k
    
.store_g:
    # Store in G[i*nl+j]
    movsd %xmm0, (%r10, %rax, 8)
    
    inc %rcx
    jmp .loop_g_j
    
.loop_g_i_inc:
    inc %r11
    jmp .loop_g_i
    
.done_g:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
    mov %rbp, %rsp
    pop %rbp
    ret
