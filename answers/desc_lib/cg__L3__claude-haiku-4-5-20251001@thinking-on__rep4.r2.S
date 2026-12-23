.section .text
.globl cg

cg:
    mov 8(%rsp), %r10       # r10 = work pointer
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12          # r12 = nx
    mov %rsi, %r13          # r13 = ny
    mov %rdx, %r14          # r14 = nz
    mov %rcx, %r15          # r15 = iters
    mov %r8, %rbx           # rbx = b
    
    mov %r12, %rax
    imulq %r13, %rax
    imulq %r14, %rax
    mov %rax, %r11          # r11 = n (total elements)
    
    mov %r10, %r8           # r8 = r array
    
    # Compute byte offsets: 8*n for p, 16*n for Ap
    mov %r11, %rax
    shlq $3, %rax            # rax = 8*n (in bytes)
    
    lea (%r8, %rax), %r10   # r10 = p array (work + 8*n)
    lea (%r8, %rax, 2), %rdx  # rdx = Ap array (work + 16*n)
    
    sub $32, %rsp
    
    xorpd %xmm7, %xmm7     # accumulate r.r
    xor %rsi, %rsi         # loop counter
    
.L_init_loop:
    cmp %r11, %rsi
    jge .L_main_loop
    
    # Decompose index rsi into (i, j, k) where index = (i*ny + j)*nz + k
    mov %rsi, %rax
    xor %rdx, %rdx
    mov %r14, %rcx
    divq %rcx               # rax = (i*ny+j), rdx = k
    movq %rdx, 0(%rsp)      # [rsp] = k
    
    xor %rdx, %rdx
    mov %r13, %rcx
    divq %rcx               # rax = i, rdx = j
    movq %rax, 8(%rsp)      # [rsp+8] = i
    movq %rdx, 16(%rsp)     # [rsp+16] = j
    
    # Load x[index] and compute 6*x[index]
    movsd (%r9, %rsi, 8), %xmm0
    movsd %xmm0, %xmm1
    addsd %xmm1, %xmm1
    addsd %xmm0, %xmm1
    addsd %xmm1, %xmm1
    
    # Subtract x[i-1,j,k] if i > 0
    cmpq $0, 8(%rsp)
    je .L_skip_im
    movq 8(%rsp), %rax
    decq %rax
    imulq %r13, %rax
    addq 16(%rsp), %rax
    imulq %r14, %rax
    addq 0(%rsp), %rax
    subsd (%r9, %rax, 8), %xmm1
.L_skip_im:
    
    # Subtract x[i+1,j,k] if i < nx-1
    movq 8(%rsp), %rax
    incq %rax
    cmp %r12, %rax
    jge .L_skip_ip
    decq %rax
    incq %rax
    imulq %r13, %rax
    addq 16(%rsp), %rax
    imulq %r14, %rax
    addq 0(%rsp), %rax
    subsd (%r9, %rax, 8), %xmm1
.L_skip_ip:
    
    # Subtract x[i,j-1,k] if j > 0
    cmpq $0, 16(%rsp)
    je .L_skip_jm
    movq 8(%rsp), %rax
    imulq %r13, %rax
    addq 16(%rsp), %rax
    decq %rax
    imulq %r14, %rax
    addq 0(%rsp), %rax
    subsd (%r9, %rax, 8), %xmm1
.L_skip_jm:
    
    # Subtract x[i,j+1,k] if j < ny-1
    movq 16(%rsp), %rax
    incq %rax
    cmp %r13, %rax
    jge .L_skip_jp
    decq %rax
    incq %rax
    movq 8(%rsp), %rcx
    imulq %r13, %rcx
    addq %rax, %rcx
    imulq %r14, %rcx
    addq 0(%rsp), %rcx
    subsd (%r9, %rcx, 8), %xmm1
.L_skip_jp:
    
    # Subtract x[i,j,k-1] if k > 0
    cmpq $0, 0(%rsp)
    je .L_skip_km
    movq 8(%rsp), %rax
    imulq %r13, %rax
    addq 16(%rsp), %rax
    imulq %r14, %rax
    addq 0(%rsp), %rax
    decq %rax
    subsd (%r9, %rax, 8), %xmm1
.L_skip_km:
    
    # Subtract x[i,j,k+1] if k < nz-1
    movq 0(%rsp), %rax
    incq %rax
    cmp %r14, %rax
    jge .L_skip_kp
    decq %rax
    incq %rax
    movq 8(%rsp), %rcx
    imulq %r13, %rcx
    addq 16(%rsp), %rcx
    imulq %r14, %rcx
    addq %rax, %rcx
    subsd (%r9, %rcx, 8), %xmm1
.L_skip_kp:
    
    # r[index] = b[index] - Ax
    movsd (%rbx, %rsi, 8), %xmm2
    subsd %xmm1, %xmm2
    movsd %xmm2, (%r8, %rsi, 8)
    movsd %xmm2, (%r10, %rsi, 8)
    
    # Accumulate r.r
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm7
    
    incq %rsi
    jmp .L_init_loop
    
.L_main_loop:
    test %r15, %r15
    jz .L_done
    
    movsd %xmm7, 24(%rsp)
    
    # Compute p.(Ap)
    xorpd %xmm0, %xmm0
    xor %rsi, %rsi
    
.L_pAp_loop:
    cmp %r11, %rsi
    jge .L_alpha
    movsd (%r10, %rsi, 8), %xmm1
    mulsd (%rdx, %rsi, 8), %xmm1
    addsd %xmm1, %xmm0
    incq %rsi
    jmp .L_pAp_loop
    
.L_alpha:
    movsd 24(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 16(%rsp)
    
    # Update x += alpha * p
    xor %rsi, %rsi
.L_upd_x:
    cmp %r11, %rsi
    jge .L_compute_Ap
    movsd 16(%rsp), %xmm0
    movsd (%r9, %rsi, 8), %xmm1
    mulsd %xmm0, %xmm1
    addsd %xmm1, (%r9, %rsi, 8)
    incq %rsi
    jmp .L_upd_x
    
.L_compute_Ap:
    # Compute Ap
    xor %rsi, %rsi
.L_Ap_loop:
    cmp %r11, %rsi
    jge .L_upd_r
    
    movq %rsi, %rax
    xor %rcx, %rcx
    mov %r14, %r8_temp
    divq %r14
    movq %rdx, 0(%rsp)
    
    xor %rdx, %rdx
    divq %r13
    movq %rax, 8(%rsp)
    movq %rdx, 16(%rsp)
    
    movsd (%r9, %rsi, 8), %xmm0
    movsd %xmm0, %xmm1
    addsd %xmm1, %xmm1
    addsd %xmm0, %xmm1
    addsd %xmm1, %xmm1
    
    cmpq $0, 8(%rsp)
    je .L_Ap_skip_im
    movq 8(%rsp), %rax
    decq %rax
    imulq %r13, %rax
    addq 16(%rsp), %rax
    imulq %r14, %rax
    addq 0(%rsp), %rax
    subsd (%r9, %rax, 8), %xmm1
.L_Ap_skip_im:
    
    movq 8(%rsp), %rax
    incq %rax
    cmp %r12, %rax
    jge .L_Ap_skip_ip
    decq %rax
    incq %rax
    imulq %r13, %rax
    addq 16(%rsp), %rax
    imulq %r14, %rax
    addq 0(%rsp), %rax
    subsd (%r9, %rax, 8), %xmm1
.L_Ap_skip_ip:
    
    cmpq $0, 16(%rsp)
    je .L_Ap_skip_jm
    movq 8(%rsp), %rax
    imulq %r13, %rax
    addq 16(%rsp), %rax
    decq %rax
    imulq %r14, %rax
    addq 0(%rsp), %rax
    subsd (%r9, %rax, 8), %xmm1
.L_Ap_skip_jm:
    
    movq 16(%rsp), %rax
    incq %rax
    cmp %r13, %rax
    jge .L_Ap_skip_jp
    decq %rax
    incq %rax
    movq 8(%rsp), %rcx
    imulq %r13, %rcx
    addq %rax, %rcx
    imulq %r14, %rcx
    addq 0(%rsp), %rcx
    subsd (%r9, %rcx, 8), %xmm1
.L_Ap_skip_jp:
    
    cmpq $0, 0(%rsp)
    je .L_Ap_skip_km
    movq 8(%rsp), %rax
    imulq %r13, %rax
    addq 16(%rsp), %rax
    imulq %r14, %rax
    addq 0(%rsp), %rax
    decq %rax
    subsd (%r9, %rax, 8), %xmm1
.L_Ap_skip_km:
    
    movq 0(%rsp), %rax
    incq %rax
    cmp %r14, %rax
    jge .L_Ap_skip_kp
    decq %rax
    incq %rax
    movq 8(%rsp), %rcx
    imulq %r13, %rcx
    addq 16(%rsp), %rcx
    imulq %r14, %rcx
    addq %rax, %rcx
    subsd (%r9, %rcx, 8), %xmm1
.L_Ap_skip_kp:
    
    movsd %xmm1, (%rdx, %rsi, 8)
    incq %rsi
    jmp .L_Ap_loop
    
.L_upd_r:
    xor %rsi, %rsi
.L_upd_r_loop:
    cmp %r11, %rsi
    jge .L_compute_rr
    movsd 16(%rsp), %xmm0
    movsd (%rdx, %rsi, 8), %xmm1
    mulsd %xmm0, %xmm1
    subsd %xmm1, (%r8, %rsi, 8)
    incq %rsi
    jmp .L_upd_r_loop
    
.L_compute_rr:
    xorpd %xmm7, %xmm7
    xor %rsi, %rsi
.L_rr_loop:
    cmp %r11, %rsi
    jge .L_beta
    movsd (%r8, %rsi, 8), %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm7
    incq %rsi
    jmp .L_rr_loop
    
.L_beta:
    movsd 24(%rsp), %xmm1
    movsd %xmm7, %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, 8(%rsp)
    
    xor %rsi, %rsi
.L_upd_p:
    cmp %r11, %rsi
    jge .L_next_iter
    movsd 8(%rsp), %xmm0
    movsd (%r10, %rsi, 8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%r8, %rsi, 8), %xmm1
    movsd %xmm1, (%r10, %rsi, 8)
    incq %rsi
    jmp .L_upd_p
    
.L_next_iter:
    movsd %xmm7, %xmm7
    decq %r15
    jmp .L_main_loop
    
.L_done:
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
