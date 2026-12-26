.section .text
.globl cg

cg:
    mov 8(%rsp), %r10       # r10 = work pointer (7th arg on stack)
    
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
    # r9 is x
    
    # Compute n = nx * ny * nz
    mov %r12, %rax
    imulq %r13, %rax
    imulq %r14, %rax
    mov %rax, %rcx          # rcx = n
    
    mov %r10, %r8           # r8 = work (base of r array)
    
    # Compute byte offsets for p and Ap arrays
    mov %rcx, %rax
    shlq $3, %rax           # rax = 8*n (in bytes)
    
    lea (%r8, %rax), %r10   # r10 = work + 8*n bytes = p array
    lea (%r8, %rax, 2), %r11 # r11 = work + 16*n bytes = Ap array
    
    sub $32, %rsp
    
    xorpd %xmm7, %xmm7     # accumulate r.r
    xor %rsi, %rsi         # loop counter
    
.L_init_loop:
    cmp %rcx, %rsi
    jge .L_main_loop
    
    # Decompose linear index rsi into (i, j, k)
    movq %rsi, %rax
    xor %edx, %edx
    divq %r14              # Divide by nz: rax = quotient, rdx = k
    movq %rdx, 0(%rsp)     # Save k on stack
    
    xor %edx, %edx
    divq %r13              # Divide by ny: rax = i, rdx = j  
    movq %rax, 8(%rsp)     # Save i
    movq %rdx, 16(%rsp)    # Save j
    
    # Compute A*x at this point: 6*x[i,j,k] - sum of neighbors
    movsd (%r9, %rsi, 8), %xmm0    # xmm0 = x[i,j,k]
    movsd %xmm0, %xmm1
    addsd %xmm1, %xmm1
    addsd %xmm0, %xmm1             # xmm1 = 3*x[i,j,k]
    addsd %xmm1, %xmm1             # xmm1 = 6*x[i,j,k]
    
    # Subtract x[i-1,j,k] if i > 0
    cmpq $0, 8(%rsp)
    jle .L_skip_im
    
    movq 8(%rsp), %rax
    decq %rax
    imulq %r13, %rax
    addq 16(%rsp), %rax
    imulq %r14, %rax
    addq 0(%rsp), %rax
    movsd (%r9, %rax, 8), %xmm2
    subsd %xmm2, %xmm1
    
.L_skip_im:
    
    # Subtract x[i+1,j,k] if i < nx-1
    movq 8(%rsp), %rax
    cmpq %r12, %rax
    jge .L_skip_ip
    
    incq %rax
    imulq %r13, %rax
    addq 16(%rsp), %rax
    imulq %r14, %rax
    addq 0(%rsp), %rax
    movsd (%r9, %rax, 8), %xmm2
    subsd %xmm2, %xmm1
    
.L_skip_ip:
    
    # Subtract x[i,j-1,k] if j > 0
    cmpq $0, 16(%rsp)
    jle .L_skip_jm
    
    movq 8(%rsp), %rax
    imulq %r13, %rax
    movq 16(%rsp), %rdx
    decq %rdx
    addq %rdx, %rax
    imulq %r14, %rax
    addq 0(%rsp), %rax
    movsd (%r9, %rax, 8), %xmm2
    subsd %xmm2, %xmm1
    
.L_skip_jm:
    
    # Subtract x[i,j+1,k] if j < ny-1
    movq 16(%rsp), %rax
    cmpq %r13, %rax
    jge .L_skip_jp
    
    incq %rax
    movq 8(%rsp), %rdx
    imulq %r13, %rdx
    addq %rax, %rdx
    imulq %r14, %rdx
    addq 0(%rsp), %rdx
    movsd (%r9, %rdx, 8), %xmm2
    subsd %xmm2, %xmm1
    
.L_skip_jp:
    
    # Subtract x[i,j,k-1] if k > 0
    cmpq $0, 0(%rsp)
    jle .L_skip_km
    
    movq 8(%rsp), %rax
    imulq %r13, %rax
    addq 16(%rsp), %rax
    imulq %r14, %rax
    movq 0(%rsp), %rdx
    decq %rdx
    addq %rdx, %rax
    movsd (%r9, %rax, 8), %xmm2
    subsd %xmm2, %xmm1
    
.L_skip_km:
    
    # Subtract x[i,j,k+1] if k < nz-1
    movq 0(%rsp), %rax
    cmpq %r14, %rax
    jge .L_skip_kp
    
    incq %rax
    movq 8(%rsp), %rdx
    imulq %r13, %rdx
    addq 16(%rsp), %rdx
    imulq %r14, %rdx
    addq %rax, %rdx
    movsd (%r9, %rdx, 8), %xmm2
    subsd %xmm2, %xmm1
    
.L_skip_kp:
    
    # r[index] = b[index] - A*x[index]
    movsd (%rbx, %rsi, 8), %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, (%r8, %rsi, 8)      # r[rsi] = b[rsi] - A*x[rsi]
    movsd %xmm0, (%r10, %rsi, 8)     # p[rsi] = r[rsi] initially
    
    # Accumulate r.r
    movsd %xmm0, %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm7
    
    incq %rsi
    jmp .L_init_loop
    
.L_main_loop:
    test %r15, %r15
    jz .L_done
    
    movsd %xmm7, 24(%rsp)   # Save old r.r
    
    # Compute p.(A*p)
    xorpd %xmm0, %xmm0
    xor %rsi, %rsi
    
.L_pAp_loop:
    cmp %rcx, %rsi
    jge .L_alpha
    
    movsd (%r10, %rsi, 8), %xmm1    # p[rsi]
    movsd (%r11, %rsi, 8), %xmm2    # Ap[rsi]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0              # accumulate in xmm0
    
    incq %rsi
    jmp .L_pAp_loop
    
.L_alpha:
    movsd 24(%rsp), %xmm1           # Old r.r
    divsd %xmm0, %xmm1              # alpha = r.r / p.Ap
    movsd %xmm1, 16(%rsp)           # Save alpha
    
    # Update x += alpha * p
    xor %rsi, %rsi
.L_upd_x:
    cmp %rcx, %rsi
    jge .L_compute_Ap
    
    movsd 16(%rsp), %xmm0           # alpha
    movsd (%r10, %rsi, 8), %xmm1    # p[rsi]
    mulsd %xmm0, %xmm1
    movsd (%r9, %rsi, 8), %xmm2     # x[rsi]
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r9, %rsi, 8)
    
    incq %rsi
    jmp .L_upd_x
    
.L_compute_Ap:
    # Compute A*p and store in Ap array
    xor %rsi, %rsi
    
.L_Ap_loop:
    cmp %rcx, %rsi
    jge .L_upd_r
    
    # Save Ap array pointer before using rdx for decomposition
    mov %r11, %r2
    
    # Decompose linear index rsi into (i, j, k)
    movq %rsi, %rax
    xor %edx, %edx
    divq %r14              # Divide by nz: rax = quotient, rdx = k
    movq %rdx, 0(%rsp)     # Save k
    
    xor %edx, %edx
    divq %r13              # Divide by ny: rax = i, rdx = j
    movq %rax, 8(%rsp)     # Save i
    movq %rdx, 16(%rsp)    # Save j
    
    # Compute A*p at this point
    movsd (%r10, %rsi, 8), %xmm0    # xmm0 = p[i,j,k]
    movsd %xmm0, %xmm1
    addsd %xmm1, %xmm1
    addsd %xmm0, %xmm1             # xmm1 = 3*p[i,j,k]
    addsd %xmm1, %xmm1             # xmm1 = 6*p[i,j,k]
    
    # Subtract p[i-1,j,k] if i > 0
    cmpq $0, 8(%rsp)
    jle .L_Ap_skip_im
    
    movq 8(%rsp), %rax
    decq %rax
    imulq %r13, %rax
    addq 16(%rsp), %rax
    imulq %r14, %rax
    addq 0(%rsp), %rax
    movsd (%r10, %rax, 8), %xmm2
    subsd %xmm2, %xmm1
    
.L_Ap_skip_im:
    
    # Subtract p[i+1,j,k] if i < nx-1
    movq 8(%rsp), %rax
    cmpq %r12, %rax
    jge .L_Ap_skip_ip
    
    incq %rax
    imulq %r13, %rax
    addq 16(%rsp), %rax
    imulq %r14, %rax
    addq 0(%rsp), %rax
    movsd (%r10, %rax, 8), %xmm2
    subsd %xmm2, %xmm1
    
.L_Ap_skip_ip:
    
    # Subtract p[i,j-1,k] if j > 0
    cmpq $0, 16(%rsp)
    jle .L_Ap_skip_jm
    
    movq 8(%rsp), %rax
    imulq %r13, %rax
    movq 16(%rsp), %rdx
    decq %rdx
    addq %rdx, %rax
    imulq %r14, %rax
    addq 0(%rsp), %rax
    movsd (%r10, %rax, 8), %xmm2
    subsd %xmm2, %xmm1
    
.L_Ap_skip_jm:
    
    # Subtract p[i,j+1,k] if j < ny-1
    movq 16(%rsp), %rax
    cmpq %r13, %rax
    jge .L_Ap_skip_jp
    
    incq %rax
    movq 8(%rsp), %rdx
    imulq %r13, %rdx
    addq %rax, %rdx
    imulq %r14, %rdx
    addq 0(%rsp), %rdx
    movsd (%r10, %rdx, 8), %xmm2
    subsd %xmm2, %xmm1
    
.L_Ap_skip_jp:
    
    # Subtract p[i,j,k-1] if k > 0
    cmpq $0, 0(%rsp)
    jle .L_Ap_skip_km
    
    movq 8(%rsp), %rax
    imulq %r13, %rax
    addq 16(%rsp), %rax
    imulq %r14, %rax
    movq 0(%rsp), %rdx
    decq %rdx
    addq %rdx, %rax
    movsd (%r10, %rax, 8), %xmm2
    subsd %xmm2, %xmm1
    
.L_Ap_skip_km:
    
    # Subtract p[i,j,k+1] if k < nz-1
    movq 0(%rsp), %rax
    cmpq %r14, %rax
    jge .L_Ap_skip_kp
    
    incq %rax
    movq 8(%rsp), %rdx
    imulq %r13, %rdx
    addq 16(%rsp), %rdx
    imulq %r14, %rdx
    addq %rax, %rdx
    movsd (%r10, %rdx, 8), %xmm2
    subsd %xmm2, %xmm1
    
.L_Ap_skip_kp:
    
    movsd %xmm1, (%r2, %rsi, 8)    # Store Ap[rsi] using saved pointer
    
    incq %rsi
    jmp .L_Ap_loop
    
.L_upd_r:
    # Update r -= alpha * Ap
    xor %rsi, %rsi
.L_upd_r_loop:
    cmp %rcx, %rsi
    jge .L_compute_rr
    
    movsd 16(%rsp), %xmm0           # alpha
    movsd (%r11, %rsi, 8), %xmm1    # Ap[rsi]
    mulsd %xmm0, %xmm1
    movsd (%r8, %rsi, 8), %xmm2     # r[rsi]
    subsd %xmm1, %xmm2
    movsd %xmm2, (%r8, %rsi, 8)
    
    incq %rsi
    jmp .L_upd_r_loop
    
.L_compute_rr:
    # Compute new r.r
    xorpd %xmm7, %xmm7
    xor %rsi, %rsi
.L_rr_loop:
    cmp %rcx, %rsi
    jge .L_beta
    
    movsd (%r8, %rsi, 8), %xmm0     # r[rsi]
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm7
    
    incq %rsi
    jmp .L_rr_loop
    
.L_beta:
    # beta = new_r.r / old_r.r
    movsd 24(%rsp), %xmm1
    movsd %xmm7, %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, 8(%rsp)            # Save beta
    
    # Update p = r + beta * p
    xor %rsi, %rsi
.L_upd_p:
    cmp %rcx, %rsi
    jge .L_next_iter
    
    movsd 8(%rsp), %xmm0            # beta
    movsd (%r10, %rsi, 8), %xmm1    # p[rsi]
    mulsd %xmm0, %xmm1
    movsd (%r8, %rsi, 8), %xmm2     # r[rsi]
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r10, %rsi, 8)
    
    incq %rsi
    jmp .L_upd_p
    
.L_next_iter:
    decq %r15
    jmp .L_main_loop
    
.L_done:
    movsd %xmm7, %xmm0      # Return r.r in xmm0 (return value in double)
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
