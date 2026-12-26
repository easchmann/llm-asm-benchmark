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
    imul %r13, %rax
    imul %r14, %rax
    mov %rax, %r11          # r11 = n (total elements)
    
    mov %r10, %r8           # r8 = r array
    
    # Compute byte offsets: 8*n for p, 16*n for Ap
    mov %r11, %rax
    shl $3, %rax            # rax = 8*n (in bytes)
    
    lea (%r10, %rax), %r9   # r9 = p array (work + 8*n)
    lea (%r10, %rax, 2), %rdx  # rdx = Ap array (work + 16*n)
    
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
    div %rcx               # rax = (i*ny+j), rdx = k
    mov %rdx, 0(%rsp)      # [rsp] = k
    
    xor %rdx, %rdx
    mov %r13, %rcx
    div %rcx               # rax = i, rdx = j
    mov %rax, 8(%rsp)      # [rsp+8] = i
    mov %rdx, 16(%rsp)     # [rsp+16] = j
    
    # Load x[index] and compute 6*x[index]
    movsd (%r9, %rsi, 8), %xmm0
    movapd %xmm0, %xmm1
    addsd %xmm1, %xmm1
    addsd %xmm0, %xmm1
    addsd %xmm1, %xmm1
    
    # Subtract x[i-1,j,k] if i > 0
    cmp $0, 8(%rsp)
    je .L_skip_im
    mov 8(%rsp), %rax
    dec %rax
    imul %r13, %rax
    add 16(%rsp), %rax
    imul %r14, %rax
    add 0(%rsp), %rax
    subsd (%r9, %rax, 8), %xmm1
.L_skip_im:
    
    # Subtract x[i+1,j,k] if i < nx-1
    mov 8(%rsp), %rax
    inc %rax
    cmp %r12, %rax
    jge .L_skip_ip
    dec %rax
    inc %rax
    imul %r13, %rax
    add 16(%rsp), %rax
    imul %r14, %rax
    add 0(%rsp), %rax
    subsd (%r9, %rax, 8), %xmm1
.L_skip_ip:
    
    # Subtract x[i,j-1,k] if j > 0
    cmp $0, 16(%rsp)
    je .L_skip_jm
    mov 8(%rsp), %rax
    imul %r13, %rax
    add 16(%rsp), %rax
    dec %rax
    imul %r14, %rax
    add 0(%rsp), %rax
    subsd (%r9, %rax, 8), %xmm1
.L_skip_jm:
    
    # Subtract x[i,j+1,k] if j < ny-1
    mov 16(%rsp), %rax
    inc %rax
    cmp %r13, %rax
    jge .L_skip_jp
    dec %rax
    inc %rax
    mov 8(%rsp), %r10
    imul %r13, %r10
    add %rax, %r10
    imul %r14, %r10
    add 0(%rsp), %r10
    subsd (%r9, %r10, 8), %xmm1
.L_skip_jp:
    
    # Subtract x[i,j,k-1] if k > 0
    cmp $0, 0(%rsp)
    je .L_skip_km
    mov 8(%rsp), %rax
    imul %r13, %rax
    add 16(%rsp), %rax
    imul %r14, %rax
    add 0(%rsp), %rax
    dec %rax
    subsd (%r9, %rax, 8), %xmm1
.L_skip_km:
    
    # Subtract x[i,j,k+1] if k < nz-1
    mov 0(%rsp), %rax
    inc %rax
    cmp %r14, %rax
    jge .L_skip_kp
    dec %rax
    inc %rax
    mov 8(%rsp), %r10
    imul %r13, %r10
    add 16(%rsp), %r10
    imul %r14, %r10
    add %rax, %r10
    subsd (%r9, %r10, 8), %xmm1
.L_skip_kp:
    
    # r[index] = b[index] - Ax
    movsd (%rbx, %rsi, 8), %xmm2
    subsd %xmm1, %xmm2
    movsd %xmm2, (%r8, %rsi, 8)
    movsd %xmm2, (%r9, %rsi, 8)
    
    # Accumulate r.r
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm7
    
    inc %rsi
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
    movsd (%r9, %rsi, 8), %xmm1
    mulsd (%rdx, %rsi, 8), %xmm1
    addsd %xmm1, %xmm0
    inc %rsi
    jmp .L_pAp_loop
    
.L_alpha:
    movsd 24(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 16(%rsp)
    
    # Update x += alpha * p
    xor %rsi, %rsi
.L_upd_x:
    cmp %r11, %rsi
    jge .L_upd_r
    movsd 16(%rsp), %xmm0
    movsd (%r9, %rsi, 8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%r9, %rsi, 8), %xmm1
    movsd %xmm1, (%r9, %rsi, 8)
    inc %rsi
    jmp .L_upd_x
    
.L_upd_r:
    # Compute Ap and update r -= alpha * Ap
    xor %rsi, %rsi
.L_upd_r_loop:
    cmp %r11, %rsi
    jge .L_compute_rr
    movsd 16(%rsp), %xmm0
    movsd (%rdx, %rsi, 8), %xmm1
    mulsd %xmm0, %xmm1
    subsd %xmm1, (%r8, %rsi, 8)
    inc %rsi
    jmp .L_upd_r_loop
    
.L_compute_rr:
    # Compute r.r
    xorpd %xmm7, %xmm7
    xor %rsi, %rsi
.L_rr_loop:
    cmp %r11, %rsi
    jge .L_beta
    movsd (%r8, %rsi, 8), %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm7
    inc %rsi
    jmp .L_rr_loop
    
.L_beta:
    movsd 24(%rsp), %xmm1
    movsd %xmm7, %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, 8(%rsp)
    
    # Update p = r + beta * p
    xor %rsi, %rsi
.L_upd_p:
    cmp %r11, %rsi
    jge .L_next_iter
    movsd 8(%rsp), %xmm0
    movsd (%r9, %rsi, 8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%r8, %rsi, 8), %xmm1
    movsd %xmm1, (%r9, %rsi, 8)
    inc %rsi
    jmp .L_upd_p
    
.L_next_iter:
    movsd %xmm7, %xmm7
    dec %r15
    jmp .L_main_loop
    
.L_done:
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
