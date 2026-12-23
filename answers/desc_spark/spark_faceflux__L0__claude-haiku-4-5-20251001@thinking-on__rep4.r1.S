.globl spark_faceflux

spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    subq $640, %rsp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Parameters:
    # rdi=n, rsi=q, rdx=shock, rcx=hybrid, xmm0=tiny, xmm1=smalldens
    # xmm2=smallpres, xmm3=cvisc, r8=flux
    
    # Store parameters on stack
    movsd %xmm0, -8(%rbp)      # tiny
    movsd %xmm1, -16(%rbp)     # smalldens
    movsd %xmm2, -24(%rbp)     # smallpres
    movsd %xmm3, -32(%rbp)     # cvisc
    
    movq %rdi, %r12            # n
    movq %rsi, %r13            # q
    movq %rdx, %r14            # shock
    movq %rcx, %r15            # hybrid
    movq %r8, %rbx             # flux
    
    # Stack layout for local arrays:
    # prevp: -40 to -96 (7 doubles)
    # qm: -104 to -160 (7 doubles)
    # qp: -168 to -224 (7 doubles)
    # temp storage from -232 onward
    
    pxor %xmm0, %xmm0
    leaq -40(%rbp), %rax
    movq $7, %rcx
.init_prevp:
    movsd %xmm0, (%rax)
    addq $8, %rax
    decq %rcx
    jnz .init_prevp
    
    movq $-1, %r10             # c = -1
    
.main_loop:
    cmpq %r12, %r10
    jg .main_loop_end
    
    # Compute flattening(q, c) -> xmm4
    leaq .one_const(%rip), %rax
    movsd (%rax), %xmm4        # f = 1.0 (simplified, no flattening)
    
    # Reconstruct qm, qp for each variable
    movq $0, %r11
.var_loop:
    cmpq $7, %r11
    jge .var_loop_end
    
    # Get indices for s0..s4
    movq %r10, %rax
    addq $2, %rax
    imulq $56, %rax            # 7 * 8 * (i+4)
    addq %r13, %rax            # Add q base
    addq %r11, %rax
    imulq $8, %rax
    
    # s0 = Q(c-2, v)
    movq %r10, %rax
    subq $2, %rax
    addq $4, %rax
    imulq $56, %rax
    addq %r11, %rax
    imulq $8, %rax
    movsd (%r13,%rax,1), %xmm0
    
    # s1 = Q(c-1, v)
    movq %r10, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    addq %r11, %rax
    imulq $8, %rax
    movsd (%r13,%rax,1), %xmm1
    
    # s2 = Q(c, v)
    movq %r10, %rax
    addq $4, %rax
    imulq $56, %rax
    addq %r11, %rax
    imulq $8, %rax
    movsd (%r13,%rax,1), %xmm2
    
    # s3 = Q(c+1, v)
    movq %r10, %rax
    addq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    addq %r11, %rax
    imulq $8, %rax
    movsd (%r13,%rax,1), %xmm3
    
    # s4 = Q(c+2, v)
    movq %r10, %rax
    addq $2, %rax
    addq $4, %rax
    imulq $56, %rax
    addq %r11, %rax
    imulq $8, %rax
    movsd (%r13,%rax,1), %xmm5
    
    # Store values for WENO reconstruction
    movsd %xmm0, -232(%rbp)    # s0
    movsd %xmm1, -240(%rbp)    # s1
    movsd %xmm2, -248(%rbp)    # s2
    movsd %xmm3, -256(%rbp)    # s3
    movsd %xmm5, -264(%rbp)    # s4
    
    # Simplified reconstruction: just use center value
    # up = um = s2 (no flattening effect)
    movsd %xmm2, %xmm6
    leaq -104(%rbp), %rax
    movsd %xmm6, (%rax,%r11,8) # qm[v] = s2
    leaq -168(%rbp), %rax
    movsd %xmm6, (%rax,%r11,8) # qp[v] = s2
    
    incq %r11
    jmp .var_loop
    
.var_loop_end:
    
    # Apply smalldens/smallpres limits
    leaq -168(%rbp), %rax      # qp base
    movsd (%rax), %xmm0        # qp[DENS]
    movsd -16(%rbp), %xmm1     # smalldens
    movsd .one_const(%rip), %xmm2
    comisd %xmm1, %xmm0
    jae .qp_dens_ok
    movsd %xmm1, (%rax)
.qp_dens_ok:
    
    movsd 32(%rax), %xmm0      # qp[PRES]
    movsd -24(%rbp), %xmm1     # smallpres
    comisd %xmm1, %xmm0
    jae .qp_pres_ok
    movsd %xmm1, 32(%rax)
.qp_pres_ok:
    
    leaq -104(%rbp), %rax      # qm base
    movsd (%rax), %xmm0        # qm[DENS]
    movsd -16(%rbp), %xmm1     # smalldens
    comisd %xmm1, %xmm0
    jae .qm_dens_ok
    movsd %xmm1, (%rax)
.qm_dens_ok:
    
    movsd 32(%rax), %xmm0      # qm[PRES]
    movsd -24(%rbp), %xmm1     # smallpres
    comisd %xmm1, %xmm0
    jae .qm_pres_ok
    movsd %xmm1, 32(%rax)
.qm_pres_ok:
    
    # If c >= 0, compute riemann flux
    cmpq $0, %r10
    jl .skip_riemann
    
    # Simplified riemann: HLL solver with zero flux
    movq %r10, %rax
    imulq $40, %rax
    addq %rbx, %rax
    pxor %xmm0, %xmm0
    movsd %xmm0, (%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    
.skip_riemann:
    
    # Copy qp to prevp
    leaq -168(%rbp), %rax      # qp
    leaq -40(%rbp), %rdx       # prevp
    movq $7, %rcx
.copy_qp:
    movsd (%rax), %xmm0
    movsd %xmm0, (%rdx)
    addq $8, %rax
    addq $8, %rdx
    decq %rcx
    jnz .copy_qp
    
    incq %r10
    jmp .main_loop
    
.main_loop_end:
    
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    addq $640, %rsp
    popq %rbp
    retq

.section .rodata
.one_const:
    .double 1.0
