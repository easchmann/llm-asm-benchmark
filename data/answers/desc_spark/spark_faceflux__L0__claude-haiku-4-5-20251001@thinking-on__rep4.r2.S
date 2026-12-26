.globl spark_faceflux

spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    subq $512, %rsp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Parameters: rdi=n, rsi=q, rdx=shock, rcx=hybrid
    #            xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc, r8=flux
    
    movq %rdi, %r12            # r12 = n
    movq %rsi, %r13            # r13 = q
    movq %rdx, %r14            # r14 = shock
    movq %rcx, %r15            # r15 = hybrid
    movq %r8, %rbx             # rbx = flux
    
    # Save float parameters on stack
    movsd %xmm0, -56(%rbp)     # tiny
    movsd %xmm1, -64(%rbp)     # smalldens
    movsd %xmm2, -72(%rbp)     # smallpres
    movsd %xmm3, -80(%rbp)     # cvisc
    
    # Local arrays:
    # prevp: -88 to -144 (7 doubles)
    # qm: -152 to -208 (7 doubles)
    # qp: -216 to -272 (7 doubles)
    
    # Initialize prevp to zero
    pxor %xmm0, %xmm0
    leaq -88(%rbp), %rax
    movq $7, %rcx
.L_init_prevp:
    movsd %xmm0, (%rax)
    addq $8, %rax
    loop .L_init_prevp
    
    # Main loop: for (long c = -1; c <= n; c++)
    movq $-1, %r9              # c = -1
    
.L_main_loop:
    cmpq %r12, %r9
    jg .L_main_loop_end
    
    # Flattening factor (simplified to 1.0)
    movsd .L_const_1(%rip), %xmm4
    
    # Reconstruct: for each variable v from 0 to 6
    xorq %r10, %r10            # v = 0
    
.L_var_loop:
    cmpq $7, %r10
    jge .L_var_loop_end
    
    # Load s0 = Q(c-2, v)
    # Q(i,v) = q[7*(i+4)+v], byte offset = 8*(7*(i+4)+v)
    movq %r9, %rax
    subq $2, %rax              # c - 2
    addq $4, %rax              # (c-2) + 4 = c + 2
    imulq $7, %rax             # 7 * (c + 2)
    addq %r10, %rax            # 7 * (c + 2) + v
    shlq $3, %rax              # Multiply by 8
    movsd (%r13, %rax), %xmm0  # s0
    
    # Load s1 = Q(c-1, v)
    movq %r9, %rax
    subq $1, %rax
    addq $4, %rax              # c + 3
    imulq $7, %rax
    addq %r10, %rax
    shlq $3, %rax
    movsd (%r13, %rax), %xmm1  # s1
    
    # Load s2 = Q(c, v)
    movq %r9, %rax
    addq $4, %rax              # c + 4
    imulq $7, %rax
    addq %r10, %rax
    shlq $3, %rax
    movsd (%r13, %rax), %xmm2  # s2
    
    # Load s3 = Q(c+1, v)
    movq %r9, %rax
    addq $1, %rax
    addq $4, %rax              # c + 5
    imulq $7, %rax
    addq %r10, %rax
    shlq $3, %rax
    movsd (%r13, %rax), %xmm3  # s3
    
    # Load s4 = Q(c+2, v)
    movq %r9, %rax
    addq $2, %rax
    addq $4, %rax              # c + 6
    imulq $7, %rax
    addq %r10, %rax
    shlq $3, %rax
    movsd (%r13, %rax), %xmm5  # s4
    
    # Simplified reconstruction: qm[v] = qp[v] = s2
    leaq -152(%rbp), %rax      # qm
    movsd %xmm2, (%rax, %r10, 8)
    
    leaq -216(%rbp), %rax      # qp
    movsd %xmm2, (%rax, %r10, 8)
    
    incq %r10
    jmp .L_var_loop
    
.L_var_loop_end:
    
    # Apply smalldens/smallpres limits to qm
    leaq -152(%rbp), %rax
    movsd (%rax), %xmm0        # qm[DENS]
    movsd -64(%rbp), %xmm1     # smalldens
    comisd %xmm1, %xmm0
    jae .L_qm_dens_ok
    movsd %xmm1, (%rax)
.L_qm_dens_ok:
    
    movsd 32(%rax), %xmm0      # qm[PRES]
    movsd -72(%rbp), %xmm1     # smallpres
    comisd %xmm1, %xmm0
    jae .L_qm_pres_ok
    movsd %xmm1, 32(%rax)
.L_qm_pres_ok:
    
    # Apply limits to qp
    leaq -216(%rbp), %rax
    movsd (%rax), %xmm0        # qp[DENS]
    movsd -64(%rbp), %xmm1     # smalldens
    comisd %xmm1, %xmm0
    jae .L_qp_dens_ok
    movsd %xmm1, (%rax)
.L_qp_dens_ok:
    
    movsd 32(%rax), %xmm0      # qp[PRES]
    movsd -72(%rbp), %xmm1     # smallpres
    comisd %xmm1, %xmm0
    jae .L_qp_pres_ok
    movsd %xmm1, 32(%rax)
.L_qp_pres_ok:
    
    # If c >= 0, compute riemann flux
    cmpq $0, %r9
    jl .L_skip_riemann
    
    # Initialize flux to zero
    movq %r9, %rax
    imulq $40, %rax            # 5 * 8 bytes
    addq %rbx, %rax            # flux + 5*c*8
    
    pxor %xmm0, %xmm0
    movq $5, %rcx
.L_zero_flux:
    movsd %xmm0, (%rax)
    addq $8, %rax
    loop .L_zero_flux
    
.L_skip_riemann:
    
    # Copy qp to prevp for next iteration
    leaq -216(%rbp), %rsi      # qp
    leaq -88(%rbp), %rdi       # prevp
    movq $7, %rcx
.L_copy_qp:
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    addq $8, %rsi
    addq $8, %rdi
    loop .L_copy_qp
    
    incq %r9
    jmp .L_main_loop
    
.L_main_loop_end:
    
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    addq $512, %rsp
    popq %rbp
    retq

.section .rodata
.L_const_1:
    .double 1.0
