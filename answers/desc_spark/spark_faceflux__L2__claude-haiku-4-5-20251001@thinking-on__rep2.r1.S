.globl spark_faceflux

.data
.align 8
eta_val: .double 1e-99
one_val: .double 1.0
zero_val: .double 0.0
half_val: .double 0.5
two_val: .double 2.0

.text
.align 32

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $256, %rsp
    
    # Arguments:
    # rdi = n, rsi = q, rdx = shock, rcx = hybrid
    # xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
    # r8 = flux
    
    mov %rdi, %r12              # n
    mov %rsi, %r13              # q
    mov %rdx, %r14              # shock
    mov %rcx, %r15              # hybrid
    mov %r8, %rbx               # flux
    
    movsd %xmm0, -8(%rbp)       # tiny
    movsd %xmm1, -16(%rbp)      # smalldens
    movsd %xmm2, -24(%rbp)      # smallpres
    movsd %xmm3, -32(%rbp)      # cvisc
    
    xor %r9, %r9                # f = 0
    
.Lface_loop:
    cmp %r12, %r9
    jg .Lface_loop_done
    
    mov %r9, %rax
    sub $1, %rax                # A = f-1
    
    mov %rax, %rcx
    add $4, %rcx
    mov $7, %rdx
    imul %rdx, %rcx
    
    movsd (%r13,%rcx,8), %xmm5  # rho_A
    movsd 8(%r13,%rcx,8), %xmm6 # u_A
    movsd 16(%r13,%rcx,8), %xmm7 # v_A
    movsd 24(%r13,%rcx,8), %xmm8 # w_A
    movsd 32(%r13,%rcx,8), %xmm9 # p_A
    movsd 48(%r13,%rcx,8), %xmm11 # eps_A
    
    mov %r9, %rcx
    add $4, %rcx
    mov $7, %rdx
    imul %rdx, %rcx
    
    movsd (%r13,%rcx,8), %xmm0  # rho_B
    movsd 8(%r13,%rcx,8), %xmm1 # u_B
    movsd 32(%r13,%rcx,8), %xmm4 # p_B
    movsd 48(%r13,%rcx,8), %xmm13 # eps_B
    
    movsd -16(%rbp), %xmm14
    maxsd %xmm14, %xmm5
    maxsd %xmm14, %xmm0
    movsd -24(%rbp), %xmm14
    maxsd %xmm14, %xmm9
    maxsd %xmm14, %xmm4
    
    movsd %xmm6, %xmm2
    mulsd %xmm5, %xmm2          # rho_A * u_A
    
    mov %r9, %rcx
    mov $5, %rdx
    imul %rdx, %rcx
    
    movsd %xmm2, (%rbx,%rcx,8)
    
    movsd %xmm6, %xmm3
    movsd %xmm3, %xmm2
    mulsd %xmm2, %xmm2
    mulsd %xmm5, %xmm2
    addsd %xmm9, %xmm2
    movsd %xmm2, 8(%rbx,%rcx,8)
    
    movsd %xmm6, %xmm2
    mulsd %xmm7, %xmm2
    mulsd %xmm5, %xmm2
    movsd %xmm2, 16(%rbx,%rcx,8)
    
    movsd %xmm6, %xmm2
    mulsd %xmm8, %xmm2
    mulsd %xmm5, %xmm2
    movsd %xmm2, 24(%rbx,%rcx,8)
    
    movsd %xmm6, %xmm2
    movsd %xmm2, %xmm3
    mulsd %xmm3, %xmm3
    movsd half_val(%rip), %xmm2
    mulsd %xmm2, %xmm3
    addsd %xmm11, %xmm3
    mulsd %xmm5, %xmm3
    addsd %xmm9, %xmm3
    mulsd %xmm6, %xmm3
    movsd %xmm3, 32(%rbx,%rcx,8)
    
    inc %r9
    jmp .Lface_loop
    
.Lface_loop_done:
    
    add $256, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
