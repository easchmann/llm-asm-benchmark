.section .rodata
.align 8
const_6:
    .double 6.0
const_m1:
    .double -1.0

.text
.globl cg
cg:
    pushq %rbp
    movq %rsp, %rbp
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    subq $96, %rsp
    
    # Save parameters
    movq %rdi, %r13        # nx
    movq %rsi, %r14        # ny
    movq %rdx, %r15        # nz
    movq %rcx, -8(%rbp)    # iters on stack
    movq %r8, %rbx         # b
    movq %r9, -16(%rbp)    # x on stack
    movq 16(%rbp), %r11    # work
    
    # Compute npts = nx*ny*nz
    movq %r13, %rax
    imulq %r14, %rax
    imulq %r15, %rax
    movq %rax, -24(%rbp)   # npts
    
    # Work array pointers
    movq %r11, -32(%rbp)   # r_ptr = work
    leaq (%r11, %rax, 8), %rcx
    movq %rcx, -40(%rbp)   # p_ptr = work + npts*8
    leaq (%rcx, %rax, 8), %rdx
    movq %rdx, -48(%rbp)   # Ap_ptr = p + npts*8
    
    # Compute initial r = b - A*x
    # First: A*x stored in r
    movq -16(%rbp), %rdi   # x (input)
    movq -32(%rbp), %rsi   # r (output)
    movq %r13, %rdx        # nx
    movq %r14, %rcx        # ny
    movq %r15, %r8         # nz
    movq %rax, %r9         # npts
    call apply_laplacian
    
    # Now: r = b - r
    movq %rbx, %rsi        # b
    movq -32(%rbp), %rdi   # r
    movq -24(%rbp), %rdx   # npts
    call subtract_arrays
    
    # Copy r to p
    movq -32(%rbp), %rsi   # r
    movq -40(%rbp), %rdi   # p
    movq -24(%rbp), %rdx   # npts
    call copy_array
    
    # Main CG loop
    xor %r12, %r12         # iteration counter
    
.loop_iter:
    cmp -8(%rbp), %r12     # compare with iters
    jge .done_iter
    
    # Compute A*p -> Ap
    movq -40(%rbp), %rdi   # p (input)
    movq -48(%rbp), %rsi   # Ap (output)
    movq %r13, %rdx        # nx
    movq %r14, %rcx        # ny
    movq %r15, %r8         # nz
    movq -24(%rbp), %r9    # npts
    call apply_laplacian
    
    # Compute alpha = r.r / p.(A*p)
    movq -32(%rbp), %rdi   # r
    movq -24(%rbp), %rsi   # npts
    call dot_product_self
    movsd %xmm0, -56(%rbp) # r.r
    
    movq -40(%rbp), %rdi   # p
    movq -48(%rbp), %rsi   # Ap
    movq -24(%rbp), %rdx   # npts
    call dot_product_two
    movsd -56(%rbp), %xmm1
    divsd %xmm0, %xmm1     # alpha = r.r / p.Ap
    movsd %xmm1, -64(%rbp) # save alpha
    
    # Update x += alpha*p
    movq -16(%rbp), %rdi   # x
    movq -40(%rbp), %rsi   # p
    movq -24(%rbp), %rdx   # npts
    movsd %xmm1, %xmm0     # alpha
    call saxpy
    
    # Update r -= alpha*Ap
    movq -32(%rbp), %rdi   # r
    movq -48(%rbp), %rsi   # Ap
    movq -24(%rbp), %rdx   # npts
    movsd -64(%rbp), %xmm0
    movsd const_m1(%rip), %xmm1
    mulsd %xmm1, %xmm0     # negate alpha
    call saxpy
    
    # Compute new r.r
    movq -32(%rbp), %rdi   # r
    movq -24(%rbp), %rsi   # npts
    call dot_product_self
    movsd %xmm0, -72(%rbp) # new r.r
    
    # Compute beta = new_r.r / old_r.r
    movsd -72(%rbp), %xmm0
    divsd -56(%rbp), %xmm0 # beta
    movsd %xmm0, -80(%rbp) # save beta
    
    # Update p = r + beta*p
    movq -32(%rbp), %rdi   # r (dest)
    movq -40(%rbp), %rsi   # p
    movq -24(%rbp), %rdx   # npts
    movsd %xmm0, %xmm0     # beta
    call saxpy_accum
    
    movq -32(%rbp), %rdi
    movq -40(%rbp), %rsi
    movq -24(%rbp), %rdx
    call copy_array        # p = r
    
    incq %r12
    jmp .loop_iter
    
.done_iter:
    # Return r.r
    movq -32(%rbp), %rdi   # r
    movq -24(%rbp), %rsi   # npts
    call dot_product_self
    
    addq $96, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

# apply_laplacian: rdi=x, rsi=y, rdx=nx, rcx=ny, r8=nz, r9=npts
apply_laplacian:
    pushq %rbx
    pushq %r12
    movq %r9, %r12         # r12 = npts
    xor %rax, %rax         # index
    
.al_init_y:
    cmp %r12, %rax
    jge .al_init_done
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rsi, %rax, 8)
    incq %rax
    jmp .al_init_y
    
.al_init_done:
    xor %r9, %r9           # i = 0
.al_loop_i:
    cmp %rdx, %r9
    jge .al_done_laplacian
    
    xor %r10, %r10         # j = 0
.al_loop_j:
    cmp %rcx, %r10
    jge .al_done_j
    
    xor %r11, %r11         # k = 0
.al_loop_k:
    cmp %r8, %r11
    jge .al_done_k
    
    # index = (i*ny + j)*nz + k
    movq %r9, %rax
    imulq %rcx, %rax
    addq %r10, %rax
    imulq %r8, %rax
    addq %r11, %rax
    
    # y[index] = 6*x[index] - sum of neighbors
    movsd (%rdi, %rax, 8), %xmm0
    movsd const_6(%rip), %xmm1
    mulsd %xmm1, %xmm0
    
    # Subtract neighbor at i-1
    cmp $0, %r9
    je .al_skip_im1
    movq %r9, %rbx
    decq %rbx
    imulq %rcx, %rbx
    addq %r10, %rbx
    imulq %r8, %rbx
    addq %r11, %rbx
    subsd (%rdi, %rbx, 8), %xmm0
.al_skip_im1:
    
    # Subtract neighbor at i+1
    movq %r9, %rbx
    incq %rbx
    cmp %rdx, %rbx
    jge .al_skip_ip1
    imulq %rcx, %rbx
    addq %r10, %rbx
    imulq %r8, %rbx
    addq %r11, %rbx
    subsd (%rdi, %rbx, 8), %xmm0
.al_skip_ip1:
    
    # Subtract neighbor at j-1
    cmp $0, %r10
    je .al_skip_jm1
    movq %r9, %rbx
    imulq %rcx, %rbx
    movq %r10, %r12
    decq %r12
    addq %r12, %rbx
    imulq %r8, %rbx
    addq %r11, %rbx
    subsd (%rdi, %rbx, 8), %xmm0
.al_skip_jm1:
    
    # Subtract neighbor at j+1
    movq %r10, %rbx
    incq %rbx
    cmp %rcx, %rbx
    jge .al_skip_jp1
    movq %r9, %r12
    imulq %rcx, %r12
    addq %rbx, %r12
    imulq %r8, %r12
    addq %r11, %r12
    subsd (%rdi, %r12, 8), %xmm0
.al_skip_jp1:
    
    # Subtract neighbor at k-1
    cmp $0, %r11
    je .al_skip_km1
    movq %r9, %rbx
    imulq %rcx, %rbx
    addq %r10, %rbx
    imulq %r8, %rbx
    movq %r11, %r12
    decq %r12
    addq %r12, %rbx
    subsd (%rdi, %rbx, 8), %xmm0
.al_skip_km1:
    
    # Subtract neighbor at k+1
    movq %r11, %rbx
    incq %rbx
    cmp %r8, %rbx
    jge .al_skip_kp1
    movq %r9, %r12
    imulq %rcx, %r12
    addq %r10, %r12
    imulq %r8, %r12
    addq %rbx, %r12
    subsd (%rdi, %r12, 8), %xmm0
.al_skip_kp1:
    
    movsd %xmm0, (%rsi, %rax, 8)
    
    incq %r11
    jmp .al_loop_k
.al_done_k:
    incq %r10
    jmp .al_loop_j
.al_done_j:
    incq %r9
    jmp .al_loop_i
.al_done_laplacian:
    popq %r12
    popq %rbx
    ret

# subtract_arrays: rdi=r, rsi=b, rdx=npts (compute r = b - r in place)
subtract_arrays:
    xor %rax, %rax
.sa_loop:
    cmp %rdx, %rax
    jge .sa_done
    movsd (%rsi, %rax, 8), %xmm0
    subsd (%rdi, %rax, 8), %xmm0
    movsd %xmm0, (%rdi, %rax, 8)
    incq %rax
    jmp .sa_loop
.sa_done:
    ret

# copy_array: rdi=dest, rsi=src, rdx=npts
copy_array:
    xor %rax, %rax
.ca_loop:
    cmp %rdx, %rax
    jge .ca_done
    movsd (%rsi, %rax, 8), %xmm0
    movsd %xmm0, (%rdi, %rax, 8)
    incq %rax
    jmp .ca_loop
.ca_done:
    ret

# saxpy: rdi=y, rsi=x, rdx=npts, xmm0=alpha (y += alpha*x)
saxpy:
    xor %rax, %rax
.sx_loop:
    cmp %rdx, %rax
    jge .sx_done
    movsd (%rsi, %rax, 8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rdi, %rax, 8), %xmm1
    movsd %xmm1, (%rdi, %rax, 8)
    incq %rax
    jmp .sx_loop
.sx_done:
    ret

# saxpy_accum: rdi=dest, rsi=src, rdx=npts, xmm0=alpha (dest = src + alpha*dest)
saxpy_accum:
    xor %rax, %rax
.sxa_loop:
    cmp %rdx, %rax
    jge .sxa_done
    movsd (%rdi, %rax, 8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rsi, %rax, 8), %xmm1
    movsd %xmm1, (%rdi, %rax, 8)
    incq %rax
    jmp .sxa_loop
.sxa_done:
    ret

# dot_product_self: rdi=array, rsi=npts, result in xmm0
dot_product_self:
    xorpd %xmm0, %xmm0
    xor %rax, %rax
.dps_loop:
    cmp %rsi, %rax
    jge .dps_done
    movsd (%rdi, %rax, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    incq %rax
    jmp .dps_loop
.dps_done:
    ret

# dot_product_two: rdi=a, rsi=b, rdx=npts, result in xmm0
dot_product_two:
    xorpd %xmm0, %xmm0
    xor %rax, %rax
.dpt_loop:
    cmp %rdx, %rax
    jge .dpt_done
    movsd (%rdi, %rax, 8), %xmm1
    mulsd (%rsi, %rax, 8), %xmm1
    addsd %xmm1, %xmm0
    incq %rax
    jmp .dpt_loop
.dpt_done:
    ret
