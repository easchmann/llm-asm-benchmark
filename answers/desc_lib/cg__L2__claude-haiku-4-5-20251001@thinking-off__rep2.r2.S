.globl cg
.text

cg:
    # Arguments (System V x86-64):
    # rdi = nx
    # rsi = ny
    # rdx = nz
    # rcx = iters
    # r8  = b (const double *)
    # r9  = x (double *)
    # [rsp+8] = work (double *)
    
    push %rbp
    mov %rsp, %rbp
    sub $80, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Local storage on stack (relative to rbp):
    # [rbp-8] = nx
    # [rbp-16] = ny
    # [rbp-24] = nz
    # [rbp-32] = iters
    # [rbp-40] = b
    # [rbp-48] = x
    # [rbp-56] = work
    # [rbp-64] = n (total grid size)
    # [rbp-72] = iter counter
    
    mov %rdi, -8(%rbp)
    mov %rsi, -16(%rbp)
    mov %rdx, -24(%rbp)
    mov %rcx, -32(%rbp)
    mov %r8, -40(%rbp)
    mov %r9, -48(%rbp)
    mov 16(%rbp), %r10
    mov %r10, -56(%rbp)
    
    # Calculate n = nx * ny * nz
    mov %rdi, %rax
    imul %rsi, %rax
    imul %rdx, %rax
    mov %rax, -64(%rbp)
    
    # work layout:
    # work[0..n-1] = r (residual)
    # work[n..2n-1] = p (search direction)
    # work[2n..3n-1] = Ap (temp)
    
    # Step 1: Compute r_0 = b - A*x_0
    # First compute A*x into work+2n
    mov -48(%rbp), %r15     # r15 = x (input vector for apply_laplacian)
    mov -56(%rbp), %r14     # r14 = work
    mov -64(%rbp), %r13     # r13 = n
    mov -8(%rbp), %r12      # r12 = nx
    mov -16(%rbp), %r11     # r11 = ny
    mov -24(%rbp), %r10     # r10 = nz
    mov -40(%rbp), %r9      # r9 = b
    
    # Call apply_laplacian(x, work+2n, nx, ny, nz, n)
    mov %r15, %rdi          # input vector
    mov %r14, %rax
    lea 0(%rax, %r13, 8), %rax
    lea 0(%rax, %r13, 8), %rsi  # work + 2n
    mov %r12, %rdx          # nx
    mov %r11, %rcx          # ny
    mov %r10, %r8           # nz
    call apply_laplacian
    
    # Now compute r = b - Ax (stored in work+2n)
    xor %rcx, %rcx
.loop_r_init:
    cmp %rcx, %r13
    jle .done_r_init
    
    mov %rcx, %rax
    imul $8, %rax
    
    # r[i] = b[i] - Ax[i]
    movsd (%r9, %rax), %xmm0
    mov %r14, %rbx
    lea 0(%rbx, %r13, 8), %rbx
    lea 0(%rbx, %r13, 8), %rbx  # Ax location
    movsd (%rbx, %rax), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%r14, %rax)
    
    inc %rcx
    jmp .loop_r_init
    
.done_r_init:
    # p_0 = r_0 (copy r to p)
    xor %rcx, %rcx
.loop_copy_r_to_p:
    cmp %rcx, %r13
    jle .done_copy_r_to_p
    
    mov %rcx, %rax
    imul $8, %rax
    movsd (%r14, %rax), %xmm0
    mov %r14, %rbx
    lea 0(%rbx, %r13, 8), %rbx  # p location = work+n
    movsd %xmm0, (%rbx, %rax)
    
    inc %rcx
    jmp .loop_copy_r_to_p
    
.done_copy_r_to_p:
    movq $0, -72(%rbp)
    
    # Main CG loop
.cg_iter_loop:
    mov -72(%rbp), %rax
    cmp -32(%rbp), %rax
    jge .cg_done
    
    # Compute rr = r^T r
    xorpd %xmm0, %xmm0
    xor %rcx, %rcx
.loop_rr:
    cmp %rcx, %r13
    jle .done_rr
    mov %rcx, %rax
    imul $8, %rax
    movsd (%r14, %rax), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .loop_rr
.done_rr:
    movsd %xmm0, %xmm15    # Save rr in xmm15
    
    # Compute A*p (p is at work+n)
    mov %r14, %rdi
    lea 0(%rdi, %r13, 8), %rdi  # p location
    mov %r14, %rsi
    lea 0(%rsi, %r13, 8), %rsi
    lea 0(%rsi, %r13, 8), %rsi  # Ap location (work+2n)
    mov %r12, %rdx          # nx
    mov %r11, %rcx          # ny
    mov %r10, %r8           # nz
    call apply_laplacian
    
    # Compute pAp = p^T * (A*p)
    xorpd %xmm0, %xmm0
    xor %rcx, %rcx
    mov %r14, %rax
    lea 0(%rax, %r13, 8), %rax  # p
    mov %r14, %rbx
    lea 0(%rbx, %r13, 8), %rbx
    lea 0(%rbx, %r13, 8), %rbx  # Ap
.loop_pap:
    cmp %rcx, %r13
    jle .done_pap
    mov %rcx, %rdx
    imul $8, %rdx
    movsd (%rax, %rdx), %xmm1
    movsd (%rbx, %rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .loop_pap
.done_pap:
    movsd %xmm0, %xmm14    # Save pAp in xmm14
    
    # alpha = rr / pAp
    movsd %xmm15, %xmm0
    divsd %xmm14, %xmm0
    movsd %xmm0, %xmm13    # Save alpha
    
    # x = x + alpha*p
    xor %rcx, %rcx
.loop_update_x:
    cmp %rcx, %r13
    jle .done_update_x
    
    mov %rcx, %rax
    imul $8, %rax
    movsd (%r15, %rax), %xmm0
    mov %r14, %rbx
    lea 0(%rbx, %r13, 8), %rbx  # p
    movsd (%rbx, %rax), %xmm1
    mulsd %xmm13, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r15, %rax)
    
    inc %rcx
    jmp .loop_update_x
    
.done_update_x:
    # r = r - alpha*Ap
    xor %rcx, %rcx
    mov %r14, %rax
    lea 0(%rax, %r13, 8), %rax
    lea 0(%rax, %r13, 8), %rax  # Ap
.loop_update_r:
    cmp %rcx, %r13
    jle .done_update_r
    
    mov %rcx, %rdx
    imul $8, %rdx
    movsd (%r14, %rdx), %xmm0
    movsd (%rax, %rdx), %xmm1
    mulsd %xmm13, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%r14, %rdx)
    
    inc %rcx
    jmp .loop_update_r
    
.done_update_r:
    # Compute rrn = r_new^T r_new
    xorpd %xmm0, %xmm0
    xor %rcx, %rcx
.loop_rrn:
    cmp %rcx, %r13
    jle .done_rrn
    mov %rcx, %rax
    imul $8, %rax
    movsd (%r14, %rax), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .loop_rrn
.done_rrn:
    movsd %xmm0, %xmm12    # Save rrn
    
    # beta = rrn / rr
    movsd %xmm12, %xmm0
    divsd %xmm15, %xmm0
    movsd %xmm0, %xmm11    # Save beta
    
    # p = r + beta*p
    xor %rcx, %rcx
    mov %r14, %rax
    lea 0(%rax, %r13, 8), %rax  # p
.loop_update_p:
    cmp %rcx, %r13
    jle .done_update_p
    
    mov %rcx, %rdx
    imul $8, %rdx
    movsd (%r14, %rdx), %xmm0
    movsd (%rax, %rdx), %xmm1
    mulsd %xmm11, %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rax, %rdx)
    
    inc %rcx
    jmp .loop_update_p
    
.done_update_p:
    incq -72(%rbp)
    jmp .cg_iter_loop
    
.cg_done:
    # Return r^T r
    xorpd %xmm0, %xmm0
    xor %rcx, %rcx
.loop_final_rr:
    cmp %rcx, %r13
    jle .done_final_rr
    mov %rcx, %rax
    imul $8, %rax
    movsd (%r14, %rax), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .loop_final_rr
.done_final_rr:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $80, %rsp
    pop %rbp
    ret

# Helper: apply_laplacian
# rdi = input vector (p)
# rsi = output vector (Ap)
# rdx = nx
# rcx = ny
# r8 = nz
apply_laplacian:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r9
    push %r10
    push %r11
    push %r12
    push %r13
    
    # rdx = nx, rcx = ny, r8 = nz
    mov %rdx, %r9           # r9 = nx
    mov %rcx, %r10          # r10 = ny
    mov %r8, %r11           # r11 = nz
    mov %rdx, %r12
    imul %rcx, %r12
    imul %r8, %r12          # r12 = n = nx*ny*nz
    
    xor %r13, %r13          # loop counter i
.lapl_loop:
    cmp %r13, %r12
    jle .lapl_done
    
    # Compute linear index to (ii, jj, kk)
    mov %r13, %rax
    mov %r11, %rbx
    xor %rdx, %rdx
    div %rbx                # rax = (i*ny+j), rdx = k = kk
    mov %rdx, %r8           # r8 = kk
    
    mov %rax, %rdx
    mov %r10, %rbx
    xor %rcx, %rcx
    div %rbx                # rax = i = ii, rdx = j = jj
    mov %rax, %rcx          # rcx = ii
    mov %rdx, %rbx          # rbx = jj
    
    # Compute 6*u[i]
    mov %r13, %rax
    imul $8, %rax
    movsd (%rdi, %rax), %xmm0
    mulsd .six(%rip), %xmm0
    
    # Subtract neighbors
    # Left: (ii-1, jj, kk)
    cmp $0, %rcx
    je .skip_left
    mov %rcx, %rax
    dec %rax
    imul %r10, %rax
    add %rbx, %rax
    imul %r11, %rax
    add %r8, %rax
    imul $8, %rax
    movsd (%rdi, %rax), %xmm1
    subsd %xmm1, %xmm0
.skip_left:
    
    # Right: (ii+1, jj, kk)
    mov %rcx, %rax
    inc %rax
    cmp %rax, %r9
    jle .skip_right
    imul %r10, %rax
    add %rbx, %rax
    imul %r11, %rax
    add %r8, %rax
    imul $8, %rax
    movsd (%rdi, %rax), %xmm1
    subsd %xmm1, %xmm0
.skip_right:
    
    # Front: (ii, jj-1, kk)
    cmp $0, %rbx
    je .skip_front
    mov %rcx, %rax
    imul %r10, %rax
    mov %rbx, %rdx
    dec %rdx
    add %rdx, %rax
    imul %r11, %rax
    add %r8, %rax
    imul $8, %rax
    movsd (%rdi, %rax), %xmm1
    subsd %xmm1, %xmm0
.skip_front:
    
    # Back: (ii, jj+1, kk)
    mov %rbx, %rax
    inc %rax
    cmp %rax, %r10
    jle .skip_back
    mov %rcx, %rax
    imul %r10, %rax
    add %rbx, %rax
    inc %rax
    imul %r11, %rax
    add %r8, %rax
    imul $8, %rax
    movsd (%rdi, %rax), %xmm1
    subsd %xmm1, %xmm0
.skip_back:
    
    # Down: (ii, jj, kk-1)
    cmp $0, %r8
    je .skip_down
    mov %rcx, %rax
    imul %r10, %rax
    add %rbx, %rax
    imul %r11, %rax
    mov %r8, %rdx
    dec %rdx
    add %rdx, %rax
    imul $8, %rax
    movsd (%rdi, %rax), %xmm1
    subsd %xmm1, %xmm0
.skip_down:
    
    # Up: (ii, jj, kk+1)
    mov %r8, %rax
    inc %rax
    cmp %rax, %r11
    jle .skip_up
    mov %rcx, %rax
    imul %r10, %rax
    add %rbx, %rax
    imul %r11, %rax
    add %r8, %rax
    inc %rax
    imul $8, %rax
    movsd (%rdi, %rax), %xmm1
    subsd %xmm1, %xmm0
.skip_up:
    
    # Store result
    mov %r13, %rax
    imul $8, %rax
    movsd %xmm0, (%rsi, %rax)
    
    inc %r13
    jmp .lapl_loop
    
.lapl_done:
    pop %r13
    pop %r12
    pop %r11
    pop %r10
    pop %r9
    pop %rbx
    pop %rbp
    ret

.data
.six: .double 6.0
