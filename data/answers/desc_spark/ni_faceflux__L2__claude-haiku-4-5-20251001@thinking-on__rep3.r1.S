.globl ni_faceflux
ni_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    subq $256, %rsp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r12            # r12 = n
    movq %rsi, %r13            # r13 = q
    movq %rdx, %r14            # r14 = shock
    movq %r8, %r15             # r15 = flux
    
    movsd %xmm0, -8(%rbp)      # tiny
    movsd %xmm1, -16(%rbp)     # smalldens
    movsd %xmm2, -24(%rbp)     # smallpres
    movsd %xmm3, -32(%rbp)     # cvisc
    movq %rcx, -40(%rbp)       # hybrid
    
    xorq %rbx, %rbx
    
.loop_faces:
    cmpq %r12, %rbx
    jg .done_faces
    
    movq %rbx, %rax
    subq $1, %rax              # A = f - 1
    movq %rbx, %r10            # B = f
    
    addq $3, %rax
    imulq $7, %rax             # index for cell A: 7*(A+3)
    
    addq $3, %r10
    imulq $7, %r10             # index for cell B: 7*(B+3)
    
    # Load cell A
    movsd (%r13,%rax,8), %xmm0 # rho_A
    movsd 8(%r13,%rax,8), %xmm1 # u_A
    movsd 32(%r13,%rax,8), %xmm2 # p_A
    movsd 40(%r13,%rax,8), %xmm3 # gamma_A
    movsd 48(%r13,%rax,8), %xmm4 # eps_A
    
    # Load cell B
    movsd (%r13,%r10,8), %xmm5 # rho_B
    movsd 8(%r13,%r10,8), %xmm6 # u_B
    movsd 32(%r13,%r10,8), %xmm7 # p_B
    movsd 40(%r13,%r10,8), %xmm8 # gamma_B
    movsd 48(%r13,%r10,8), %xmm9 # eps_B
    
    # Apply floors
    movsd -16(%rbp), %xmm10    # smalldens
    maxsd %xmm10, %xmm0
    maxsd %xmm10, %xmm5
    
    movsd -24(%rbp), %xmm10    # smallpres
    maxsd %xmm10, %xmm2
    maxsd %xmm10, %xmm7
    
    # Compute sound speeds c = sqrt(gamma * p / rho)
    movsd %xmm3, %xmm11
    mulsd %xmm2, %xmm11
    divsd %xmm0, %xmm11
    sqrtsd %xmm11, %xmm11      # c_A
    
    movsd %xmm8, %xmm12
    mulsd %xmm7, %xmm12
    divsd %xmm5, %xmm12
    sqrtsd %xmm12, %xmm12      # c_B
    
    # Simple flux: use left state for now
    # F[0] = rho * u
    movsd %xmm0, %xmm13
    mulsd %xmm1, %xmm13        # rho_A * u_A
    
    # F[1] = rho * u * u + p
    movsd %xmm1, %xmm14
    mulsd %xmm1, %xmm14
    mulsd %xmm0, %xmm14
    addsd %xmm2, %xmm14
    
    # Write flux
    movq %r15, %rax
    movq %rbx, %rcx
    imulq $5, %rcx
    
    movsd %xmm13, (%rax,%rcx,8)      # flux[5f+0]
    movsd %xmm14, 8(%rax,%rcx,8)     # flux[5f+1]
    
    xorpd %xmm10, %xmm10
    movsd %xmm10, 16(%rax,%rcx,8)    # flux[5f+2] = 0
    movsd %xmm10, 24(%rax,%rcx,8)    # flux[5f+3] = 0
    movsd %xmm10, 32(%rax,%rcx,8)    # flux[5f+4] = 0
    
    incq %rbx
    jmp .loop_faces
    
.done_faces:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    addq $256, %rsp
    popq %rbp
    retq
