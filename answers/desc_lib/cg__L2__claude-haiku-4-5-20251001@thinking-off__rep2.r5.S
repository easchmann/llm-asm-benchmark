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
    sub $96, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Stack frame:
    # -8(rbp): nx
    # -16(rbp): ny
    # -24(rbp): nz
    # -32(rbp): iters
    # -40(rbp): b
    # -48(rbp): x
    # -56(rbp): work
    # -64(rbp): n = nx*ny*nz
    # -72(rbp): iter counter
    # -80(rbp): rr (current)
    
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
    
    # Handle iters == 0 case
    cmp $0, %rcx
    je .return_zero
    
    mov -48(%rbp), %r15     # r15 = x
    mov -56(%rbp), %r14     # r14 = work
    mov -64(%rbp), %r13     # r13 = n
    mov -8(%rbp), %r12      # r12 = nx
    mov -16(%rbp), %r11     # r11 = ny
    mov -24(%rbp), %r10     # r10 = nz
    mov -40(%rbp), %r9      # r9 = b
    
    # Step 1: Compute A*x_0 into work+2n
    mov %r15, %rdi
    lea (,%r13,8), %rax
    lea (%r14,%rax,2), %rsi  # work + 2n
    mov %r12, %rdx
    mov %r11, %rcx
    mov %r10, %r8
    call apply_laplacian
    
    # Compute r_0 = b - A*x_0
    xor %rcx, %rcx
.loop_r_init:
    cmp %r13, %rcx
    jge .done_r_init
    
    mov %rcx, %rax
    shl $3, %rax
    
    movsd (%r9, %rax), %xmm0
    lea (,%r13,8), %rbx
    lea (%r14,%rbx,2), %rbx
    movsd (%rbx, %rax), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%r14, %rax)
    
    inc %rcx
    jmp .loop_r_init
    
.done_r_init:
    # p_0 = r_0
    xor %rcx, %rcx
.loop_copy_r_to_p:
    cmp %r13, %rcx
    jge .done_copy_r_to_p
    
    mov %rcx, %rax
    shl $3, %rax
    movsd (%r14, %rax), %xmm0
    lea (,%r13,8), %rbx
    movsd %xmm0, (%r14,%rbx, %rcx,8)
    
    inc %rcx
    jmp .loop_copy_r_to_p
    
.done_copy_r_to_p:
    movq $0, -72(%rbp)
    
    # Main CG loop
.cg_iter_loop:
    mov -72(%rbp), %rax
    cmp -32(%rbp), %rax
    jge .cg_done
    
    # Compute rr = r^T r (r is in work[0..n-1])
    xorpd %xmm0, %xmm0
    xor %rcx, %rcx
.loop_rr:
    cmp %r13, %rcx
    jge .done_rr
    mov %rcx, %rax
    shl $3, %rax
    movsd (%r14, %rax), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .loop_rr
.done_rr:
    movsd %xmm0, -80(%rbp)
    
    # Compute A*p (p is in work[n..2n-1], store result in work[2n..3n-1])
    lea (,%r13,8), %rax
    mov %r14, %rdi
    add %rax, %rdi              # p pointer
    lea (%r14,%rax,2), %rsi     # Ap pointer
    mov %r12, %rdx
    mov %r11, %rcx
    mov %r10, %r8
    call apply_laplacian
    
    # Compute pAp = p^T * (A*p)
    xorpd %xmm0, %xmm0
    xor %rcx, %rcx
    lea (,%r13,8), %rax
    mov %r14, %rbx
    add %rax, %rbx              # p pointer
    lea (%r14,%rax,2), %r8      # Ap pointer
.loop_pap:
    cmp %r13, %rcx
    jge .done_pap
    mov %rcx, %rdx
    shl $3, %rdx
    movsd (%rbx, %rdx), %xmm1
    movsd (%r8, %rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .loop_pap
.done_pap:
    
    # alpha = rr / pAp
    movsd -80(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, %xmm13
    
    # x = x + alpha*p
    xor %rcx, %rcx
    lea (,%r13,8), %rax
    mov %r14, %rbx
    add %rax, %rbx              # p pointer
.loop_update_x:
    cmp %r13, %rcx
    jge .done_update_x
    
    mov %rcx, %rdx
    shl $3, %rdx
    movsd (%r15, %rdx), %xmm0
    movsd (%rbx, %rdx), %xmm1
    mulsd %xmm13, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r15, %rdx)
    
    inc %rcx
    jmp .loop_update_x
    
.done_update_x:
    # r = r - alpha*Ap
    xor %rcx, %rcx
    lea (,%r13,8), %rax
    lea (%r14,%rax,2), %r8      # Ap pointer
.loop_update_r:
    cmp %r13, %rcx
    jge .done_update_r
    
    mov %rcx, %rdx
    shl $3, %rdx
    movsd (%r14, %rdx), %xmm0
    movsd (%r8, %rdx), %xmm1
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
    cmp %r13, %rcx
    jge .done_rrn
    mov %rcx, %rax
    shl $3, %rax
    movsd (%r14, %rax), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .loop_rrn
.done_rrn:
    movsd %xmm0, %xmm12
    
    # beta = rrn / rr
    movsd -80(%rbp), %xmm0
    divsd %xmm0, %xmm12
    movsd %xmm12, %xmm11
    
    # p = r + beta*p
    xor %rcx, %rcx
    lea (,%r13,8), %rax
    mov %r14, %rbx
    add %rax, %rbx              # p pointer
.loop_update_p:
    cmp %r13, %rcx
    jge .done_update_p
    
    mov %rcx, %rdx
    shl $3, %rdx
    movsd (%r14, %rdx), %xmm0
    movsd (%rbx, %rdx), %xmm1
    mulsd %xmm11, %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rbx, %rdx)
    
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
    cmp %r13, %rcx
    jge .done_final_rr
    mov %rcx, %rax
    shl $3, %rax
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
    add $96, %rsp
    pop %rbp
    ret

.return_zero:
    xorpd %xmm0, %xmm0
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $96, %rsp
    pop %rbp
    ret

apply_laplacian:
    # rdi = input vector
    # rsi = output vector
    # rdx = nx
    # rcx = ny
    # r8 = nz
    
    push %rbp
    mov %rsp, %rbp
    sub $32, %rsp
    push %rbx
    push %r9
    push %r10
    push %r11
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdx, %r9       # nx
    mov %rcx, %r10      # ny
    mov %r8, %r11       # nz
    
    mov %r9, %r12
    imul %r10, %r12
    imul %r11, %r12     # r12 = n
    
    xor %r13, %r13      # idx = 0
    
.lapl_loop:
    cmp %r12, %r13
    jge .lapl_done
    
    # Convert linear index to (i, j, k)
    mov %r13, %rax
    xor %rdx, %rdx
    mov %r11, %rcx
    div %rcx
    mov %rdx, %r14      # k = idx % nz
    
    # rax now contains idx / nz
    mov %rax, %rdx
    xor %rax, %rax
    mov %r10, %rcx
    div %rcx
    mov %rdx, %rbx      # j = (idx/nz) % ny
    mov %rax, %r15      # i = idx/(nz*ny)
    
    # Load u[idx] and compute 6*u[idx]
    mov %r13, %rax
    imul $8, %rax
    movsd (%rdi, %rax), %xmm0
    movsd %xmm0, %xmm1
    addsd %xmm1, %xmm0  # *2
    movsd %xmm0, %xmm1
    addsd %xmm1, %xmm0  # *4
    addsd %xmm1, %xmm0  # *6
    
    # Left: i-1
    test %r15, %r15
    jz .skip_left
    mov %r15, %rax
    dec %rax
    imul %r10, %rax
    add %rbx, %rax
    imul %r11, %rax
    add %r14, %rax
    imul $8, %rax
    movsd (%rdi, %rax), %xmm1
    subsd %xmm1, %xmm0
.skip_left:
    
    # Right: i+1
    mov %r15, %rax
    inc %rax
    cmp %rax, %r9
    jle .skip_right
    dec %rax
    imul %r10, %rax
    add %rbx, %rax
    imul %r11, %rax
    add %r14, %rax
    mov %rax, %rcx
    mov %r15, %rax
    inc %rax
    imul %r10, %rax
    add %rbx, %rax
    imul %r11, %rax
    add %r14, %rax
    imul $8, %rax
    movsd (%rdi, %rax), %xmm1
    subsd %xmm1, %xmm0
.skip_right:
    
    # Front: j-1
    test %rbx, %rbx
    jz .skip_front
    mov %r15, %rax
    imul %r10, %rax
    mov %rbx, %rcx
    dec %rcx
    add %rcx, %rax
    imul %r11, %rax
    add %r14, %rax
    imul $8, %rax
    movsd (%rdi, %rax), %xmm1
    subsd %xmm1, %xmm0
.skip_front:
    
    # Back: j+1
    mov %rbx, %rax
    inc %rax
    cmp %rax, %r10
    jle .skip_back
    mov %r15, %rax
    imul %r10, %rax
    mov %rbx, %rcx
    inc %rcx
    add %rcx, %rax
    imul %r11, %rax
    add %r14, %rax
    imul $8, %rax
    movsd (%rdi, %rax), %xmm1
    subsd %xmm1, %xmm0
.skip_back:
    
    # Down: k-1
    test %r14, %r14
    jz .skip_down
    mov %r15, %rax
    imul %r10, %rax
    add %rbx, %rax
    imul %r11, %rax
    mov %r14, %rcx
    dec %rcx
    add %rcx, %rax
    imul $8, %rax
    movsd (%rdi, %rax), %xmm1
    subsd %xmm1, %xmm0
.skip_down:
    
    # Up: k+1
    mov %r14, %rax
    inc %rax
    cmp %rax, %r11
    jle .skip_up
    mov %r15, %rax
    imul %r10, %rax
    add %rbx, %rax
    imul %r11, %rax
    mov %r14, %rcx
    inc %rcx
    add %rcx, %rax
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
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %r11
    pop %r10
    pop %r9
    pop %rbx
    add $32, %rsp
    pop %rbp
    ret
