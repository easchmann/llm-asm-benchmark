.globl cg
cg:
    # Arguments: rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, [rbp+16]=work
    push rbp
    mov rbp, rsp
    sub rsp, 96
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Save parameters in preserved registers
    mov r15, rdi        # r15 = nx
    mov r14, rsi        # r14 = ny
    mov r13, rdx        # r13 = nz
    mov r12, rcx        # r12 = iters
    mov r11, r8         # r11 = b
    mov r10, r9         # r10 = x
    mov r9, [rbp+16]    # r9 = work
    
    # Compute npts = nx*ny*nz
    mov rax, r15
    imul rax, r14
    imul rax, r13
    mov r8, rax         # r8 = npts
    
    # Setup work array pointers
    mov rbx, r9         # rbx = r (residual)
    lea rcx, [r9 + r8*8]
    mov [rbp-8], rcx    # p_ptr
    lea rcx, [rcx + r8*8]
    mov [rbp-16], rcx   # Ap_ptr
    
    # Save additional values
    mov [rbp-24], r8    # npts
    mov [rbp-32], r15   # nx
    mov [rbp-40], r14   # ny
    mov [rbp-48], r13   # nz
    mov [rbp-56], r12   # iters
    mov [rbp-64], r11   # b
    mov [rbp-72], r10   # x
    mov [rbp-80], rbx   # r_ptr
    
    # Compute initial r = b - A*x
    # First: apply A to x, store in r
    mov rdi, r10        # x
    mov rsi, rbx        # r (destination)
    call apply_laplacian
    
    # Now: r = b - r (element-wise subtraction)
    mov rcx, [rbp-24]   # npts
    mov rsi, r11        # b
    mov rdi, rbx        # r
    xor r8, r8
.subtract_loop:
    cmp r8, rcx
    jge .subtract_done
    movsd xmm0, [rsi + r8*8]
    subsd xmm0, [rdi + r8*8]
    movsd [rdi + r8*8], xmm0
    inc r8
    jmp .subtract_loop
.subtract_done:
    
    # Copy r to p
    mov rcx, [rbp-24]   # npts
    mov rsi, rbx        # r
    mov rdi, [rbp-8]    # p_ptr
    xor r8, r8
.copy_loop:
    cmp r8, rcx
    jge .copy_done
    movsd xmm0, [rsi + r8*8]
    movsd [rdi + r8*8], xmm0
    inc r8
    jmp .copy_loop
.copy_done:
    
    # Main CG iterations
    xor r12d, r12d      # iteration counter
.cg_loop:
    cmp r12d, [rbp-56]
    jge .cg_done
    
    # Compute A*p, store in Ap
    mov rdi, [rbp-8]    # p
    mov rsi, [rbp-16]   # Ap
    call apply_laplacian
    
    # Compute r.r
    mov rsi, rbx        # r
    call dot_product    # result in xmm0
    movsd [rbp-88], xmm0    # save old r.r
    
    # Compute p.(A*p)
    mov rsi, [rbp-8]    # p
    mov rdi, [rbp-16]   # Ap
    call dot_product_two
    movsd xmm1, xmm0    # xmm1 = p.(Ap)
    
    # Compute alpha = r.r / p.(A*p)
    movsd xmm0, [rbp-88]
    divsd xmm0, xmm1    # alpha in xmm0
    movsd [rbp-96], xmm0    # save alpha
    
    # Update x = x + alpha*p
    mov rsi, [rbp-8]    # p
    movsd xmm1, xmm0    # alpha
    mov rdi, r10        # x
    call saxpy_add
    
    # Update r = r - alpha*(A*p)
    mov rsi, [rbp-16]   # Ap
    movsd xmm1, [rbp-96]
    xorpd xmm1, [rel negmask]  # negate alpha
    mov rdi, rbx        # r
    call saxpy_add
    
    # Compute new r.r
    mov rsi, rbx        # r
    call dot_product
    movsd xmm2, xmm0    # new r.r in xmm2
    
    # Compute beta = new_r.r / old_r.r
    movsd xmm0, xmm2
    divsd xmm0, [rbp-88]
    movsd [rbp-96], xmm0    # save beta
    
    # Update p = r + beta*p
    mov rsi, [rbp-8]    # p
    movsd xmm1, [rbp-96]
    mov rdi, rbx        # r
    call saxpy_add_reverse
    
    inc r12d
    jmp .cg_loop
    
.cg_done:
    # Compute and return final r.r
    mov rsi, rbx        # r
    call dot_product
    
    # xmm0 contains the return value
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    leave
    ret

# Apply Laplacian: y = A*x
# rdi = x, rsi = y
apply_laplacian:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    mov r15, rdi        # x
    mov r14, rsi        # y
    mov r13, [rbp+24]   # npts (from stack context)
    mov r12, [rbp+32]   # nx
    mov r11, [rbp+40]   # ny
    mov r10, [rbp+48]   # nz
    
    # Initialize y to 0
    xor r8, r8
.init_loop:
    cmp r8, r13
    jge .init_done
    movsd xmm0, [rel zero]
    movsd [r14 + r8*8], xmm0
    inc r8
    jmp .init_loop
    
.init_done:
    # Iterate over all grid points
    xor rbx, rbx        # i = 0
.loop_i:
    cmp rbx, r12
    jge .done_laplacian
    
    xor r8, r8          # j = 0
.loop_j:
    cmp r8, r11
    jge .done_j
    
    xor r9, r9          # k = 0
.loop_k:
    cmp r9, r10
    jge .done_k
    
    # Compute index = (i*ny + j)*nz + k
    mov rax, rbx
    imul rax, r11
    add rax, r8
    imul rax, r10
    add rax, r9         # rax = index
    
    # y[index] = 6*x[index] - sum of neighbors
    movsd xmm0, [r15 + rax*8]
    mulsd xmm0, [rel six]
    
    # Subtract neighbors
    # i-1
    cmp rbx, 0
    je .skip_im1
    mov rcx, rbx
    dec rcx
    imul rcx, r11
    add rcx, r8
    imul rcx, r10
    add rcx, r9
    subsd xmm0, [r15 + rcx*8]
.skip_im1:
    
    # i+1
    mov rcx, rbx
    inc rcx
    cmp rcx, r12
    jge .skip_ip1
    imul rcx, r11
    add rcx, r8
    imul rcx, r10
    add rcx, r9
    subsd xmm0, [r15 + rcx*8]
.skip_ip1:
    
    # j-1
    cmp r8, 0
    je .skip_jm1
    mov rcx, rbx
    imul rcx, r11
    add rcx, r8
    dec rcx
    imul rcx, r10
    add rcx, r9
    subsd xmm0, [r15 + rcx*8]
.skip_jm1:
    
    # j+1
    mov rcx, r8
    inc rcx
    cmp rcx, r11
    jge .skip_jp1
    mov rcx, rbx
    imul rcx, r11
    add rcx, r8
    inc rcx
    imul rcx, r10
    add rcx, r9
    subsd xmm0, [r15 + rcx*8]
.skip_jp1:
    
    # k-1
    cmp r9, 0
    je .skip_km1
    mov rcx, rbx
    imul rcx, r11
    add rcx, r8
    imul rcx, r10
    add rcx, r9
    dec rcx
    subsd xmm0, [r15 + rcx*8]
.skip_km1:
    
    # k+1
    mov rcx, r9
    inc rcx
    cmp rcx, r10
    jge .skip_kp1
    mov rcx, rbx
    imul rcx, r11
    add rcx, r8
    imul rcx, r10
    add rcx, r9
    inc rcx
    subsd xmm0, [r15 + rcx*8]
.skip_kp1:
    
    movsd [r14 + rax*8], xmm0
    
    inc r9
    jmp .loop_k
.done_k:
    inc r8
    jmp .loop_j
.done_j:
    inc rbx
    jmp .loop_i
    
.done_laplacian:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    leave
    ret

# Compute dot product of array with itself
# rsi = array, result in xmm0
dot_product:
    xorpd xmm0, xmm0
    xor rcx, rcx
    mov r8, [rbp-24]    # npts
.dot_loop:
    cmp rcx, r8
    jge .dot_done
    movsd xmm1, [rsi + rcx*8]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    inc rcx
    jmp .dot_loop
.dot_done:
    ret

# Compute dot product of two arrays
# rsi = array1, rdi = array2, result in xmm0
dot_product_two:
    xorpd xmm0, xmm0
    xor rcx, rcx
    mov r8, [rbp-24]    # npts
.dot2_loop:
    cmp rcx, r8
    jge .dot2_done
    movsd xmm1, [rsi + rcx*8]
    mulsd xmm1, [rdi + rcx*8]
    addsd xmm0, xmm1
    inc rcx
    jmp .dot2_loop
.dot2_done:
    ret

# SAXPY: y = y + alpha*x
# rdi = y, rsi = x, xmm1 = alpha
saxpy_add:
    mov r8, [rbp-24]    # npts
    xor rcx, rcx
.saxpy_loop:
    cmp rcx, r8
    jge .saxpy_done
    movsd xmm0, [rsi + rcx*8]
    mulsd xmm0, xmm1
    addsd xmm0, [rdi + rcx*8]
    movsd [rdi + rcx*8], xmm0
    inc rcx
    jmp .saxpy_loop
.saxpy_done:
    ret

# SAXPY reverse: y = x + alpha*y (for p = r + beta*p)
# rdi = target(r), rsi = source(p), xmm1 = beta
saxpy_add_reverse:
    mov r8, [rbp-24]    # npts
    xor rcx, rcx
.saxpy_rev_loop:
    cmp rcx, r8
    jge .saxpy_rev_done
    movsd xmm0, [rsi + rcx*8]
    mulsd xmm0, xmm1
    addsd xmm0, [rdi + rcx*8]
    movsd [rsi + rcx*8], xmm0
    inc rcx
    jmp .saxpy_rev_loop
.saxpy_rev_done:
    ret

.align 8
zero:       .double 0.0
six:        .double 6.0
negmask:    .long 0, 0x80000000
