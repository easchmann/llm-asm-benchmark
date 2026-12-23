.text
.globl spark_faceflux
.type spark_faceflux, @function

spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $616, %rsp
    
    # Save arguments
    movq %rdi, -8(%rbp)      # n
    movq %rsi, -16(%rbp)     # q
    movq %rdx, -24(%rbp)     # shock
    movq %rcx, -32(%rbp)     # hybrid
    movsd %xmm0, -40(%rbp)   # tiny
    movsd %xmm1, -48(%rbp)   # smalldens
    movsd %xmm2, -56(%rbp)   # smallpres
    movsd %xmm3, -64(%rbp)   # cvisc
    movq %r8, -72(%rbp)      # flux
    
    # Allocate arrays: prevp[7], qm[7], qp[7]
    # prevp at -80(%rbp), qm at -136(%rbp), qp at -192(%rbp)
    
    # Loop c from -1 to n
    movq $-1, %r15           # c
    
.loop_c:
    # Save c
    movq %r15, -200(%rbp)
    
    # Compute flattening(q, c)
    movq -16(%rbp), %rdi     # q
    movq %r15, %rsi          # c
    call flattening
    movsd %xmm0, -208(%rbp)  # f
    
    # Call reconstruct
    movq -16(%rbp), %rdi     # q
    movq %r15, %rsi          # i
    movsd -208(%rbp), %xmm0  # f
    movsd -48(%rbp), %xmm1   # smalldens
    movsd -56(%rbp), %xmm2   # smallpres
    leaq -136(%rbp), %rdx    # qm
    leaq -192(%rbp), %rcx    # qp
    call reconstruct
    
    # Restore c
    movq -200(%rbp), %r15
    
    # if c >= 0
    cmpq $0, %r15
    jl .skip_flux
    
    # Compute face index and flux pointer
    movq %r15, %rax
    imulq $5, %rax
    addq -72(%rbp), %rax     # flux + 5*c
    movq %rax, -216(%rbp)    # F
    
    # Compute a = &Q(c-1,0), b = &Q(c,0)
    movq %r15, %rax
    decq %rax
    imulq $7, %rax
    addq $28, %rax
    shlq $3, %rax
    addq -16(%rbp), %rax
    movq %rax, -224(%rbp)    # a
    
    movq %r15, %rax
    imulq $7, %rax
    addq $28, %rax
    shlq $3, %rax
    addq -16(%rbp), %rax
    movq %rax, -232(%rbp)    # b
    
    # Compute hll flag: hybrid && (shock[c] || shock[c+1])
    movq -32(%rbp), %rax
    testq %rax, %rax
    je .hll_false
    movq -24(%rbp), %rcx
    movq %r15, %rdx
    movq (%rcx,%rdx,8), %rax
    testq %rax, %rax
    jne .hll_true
    movq %r15, %rdx
    incq %rdx
    movq (%rcx,%rdx,8), %rax
    testq %rax, %rax
    jne .hll_true
.hll_false:
    xorl %r9d, %r9d
    jmp .hll_done
.hll_true:
    movl $1, %r9d
.hll_done:
    
    # Call riemann
    leaq -80(%rbp), %rdi     # prevp
    leaq -136(%rbp), %rsi    # qm
    movq %r9, %rcx           # hll
    movsd -40(%rbp), %xmm0   # tiny
    movq -216(%rbp), %r8     # F
    call riemann
    
    # Compute avisc
    movq -224(%rbp), %rax    # a
    movq -232(%rbp), %rbx    # b
    movsd 8(%rax), %xmm0     # a[VELX]
    movsd 8(%rbx), %xmm1     # b[VELX]
    subsd %xmm1, %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0       # max(0, diff)
    mulsd -64(%rbp), %xmm0   # cvisc * diff
    movsd %xmm0, -240(%rbp)  # avisc
    
    # Compute ea
    movsd (%rax), %xmm0      # a[DENS]
    movsd 8(%rax), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%rax), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%rax), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd .p5(%rip), %xmm1
    mulsd %xmm0, %xmm1
    movsd 48(%rax), %xmm0
    addsd %xmm0, %xmm1
    movsd %xmm1, -248(%rbp)  # ea
    
    # Compute eb
    movsd (%rbx), %xmm0      # b[DENS]
    movsd 8(%rbx), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%rbx), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%rbx), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd .p5(%rip), %xmm1
    mulsd %xmm0, %xmm1
    movsd 48(%rbx), %xmm0
    addsd %xmm0, %xmm1
    movsd %xmm1, -256(%rbp)  # eb
    
    # Update F with artificial viscosity
    movq -216(%rbp), %rax    # F
    movsd -240(%rbp), %xmm7  # avisc
    
    # F[0]
    movsd (%rax), %xmm0
    movq -224(%rbp), %rcx
    movsd (%rcx), %xmm1
    movq -232(%rbp), %rdx
    subsd (%rdx), %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rax)
    
    # F[1]
    movsd 8(%rax), %xmm0
    movsd (%rcx), %xmm1
    movsd 8(%rcx), %xmm2
    mulsd %xmm2, %xmm1
    movsd (%rdx), %xmm2
    movsd 8(%rdx), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 8(%rax)
    
    # F[2]
    movsd 16(%rax), %xmm0
    movsd (%rcx), %xmm1
    movsd 16(%rcx), %xmm2
    mulsd %xmm2, %xmm1
    movsd (%rdx), %xmm2
    movsd 16(%rdx), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 16(%rax)
    
    # F[3]
    movsd 24(%rax), %xmm0
    movsd (%rcx), %xmm1
    movsd 24(%rcx), %xmm2
    mulsd %xmm2, %xmm1
    movsd (%rdx), %xmm2
    movsd 24(%rdx), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 24(%rax)
    
    # F[4]
    movsd 32(%rax), %xmm0
    movsd -248(%rbp), %xmm1
    movsd -256(%rbp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 32(%rax)
    
.skip_flux:
    # Copy qp to prevp
    leaq -192(%rbp), %rsi
    leaq -80(%rbp), %rdi
    movl $7, %ecx
    rep movsq
    
    # Increment c
    incq %r15
    movq -8(%rbp), %rax
    cmpq %rax, %r15
    jle .loop_c
    
.done:
    addq $616, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

# flattening function
flattening:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    subq $96, %rsp
    
    movq %rdi, -8(%rbp)     # q
    movq %rsi, -16(%rbp)    # i
    movsd .one(%rip), %xmm0 # m = 1.0
    
    # for ii = i-1 to i+1
    movq -16(%rbp), %rax
    decq %rax
    movq %rax, -24(%rbp)    # ii
    
.flat_loop:
    # dp = Q(ii+1,PRES) - Q(ii-1,PRES)
    movq -8(%rbp), %rax
    movq -24(%rbp), %rcx
    incq %rcx
    imulq $7, %rcx
    addq $28, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd 32(%rax), %xmm1
    movq -8(%rbp), %rax
    movq -24(%rbp), %rcx
    decq %rcx
    imulq $7, %rcx
    addq $28, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd 32(%rax), %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm1, -32(%rbp)
    
    # dp2 = Q(ii+2,PRES) - Q(ii-2,PRES)
    movq -8(%rbp), %rax
    movq -24(%rbp), %rcx
    addq $2, %rcx
    imulq $7, %rcx
    addq $28, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd 32(%rax), %xmm1
    movq -8(%rbp), %rax
    movq -24(%rbp), %rcx
    subq $2, %rcx
    imulq $7, %rcx
    addq $28, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd 32(%rax), %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm1, -40(%rbp)
    
    # ad = |dp|, ad2 = |dp2|
    movsd -32(%rbp), %xmm1
    andpd .absmask(%rip), %xmm1
    movsd %xmm1, -48(%rbp)
    movsd -40(%rbp), %xmm1
    andpd .absmask(%rip), %xmm1
    movsd %xmm1, -56(%rbp)
    
    # beta = ad / max(ad2, 1e-99)
    movsd -56(%rbp), %xmm1
    comisd .eps99(%rip), %xmm1
    ja .ad2_ok
    movsd .eps99(%rip), %xmm1
.ad2_ok:
    movsd -48(%rbp), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, -64(%rbp)
    
    # z = ad / (Q(ii,GAMC) * Q(ii,PRES))
    movq -8(%rbp), %rax
    movq -24(%rbp), %rcx
    imulq $7, %rcx
    addq $28, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd 40(%rax), %xmm1
    movsd 32(%rax), %xmm2
    mulsd %xmm2, %xmm1
    movsd -48(%rbp), %xmm2
    divsd %xmm1, %xmm2
    movsd %xmm2, -72(%rbp)
    
    # f = clamp((0.85 - beta) / 0.10)
    movsd .p85(%rip), %xmm1
    subsd -64(%rbp), %xmm1
    divsd .p10(%rip), %xmm1
    # clamp to [0,1]
    pxor %xmm2, %xmm2
    maxsd %xmm2, %xmm1
    movsd .one(%rip), %xmm2
    minsd %xmm2, %xmm1
    movsd %xmm1, -80(%rbp)
    
    # if Q(ii+1,VELX) < Q(ii-1,VELX)
    movq -8(%rbp), %rax
    movq -24(%rbp), %rcx
    incq %rcx
    imulq $7, %rcx
    addq $28, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd 8(%rax), %xmm1
    movq -8(%rbp), %rax
    movq -24(%rbp), %rcx
    decq %rcx
    imulq $7, %rcx
    addq $28, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd 8(%rax), %xmm2
    comisd %xmm2, %xmm1
    jae .vel_not_less
    
    # fz = clamp((0.75 - z) / 0.50)
    movsd .p75(%rip), %xmm1
    subsd -72(%rbp), %xmm1
    divsd .p50(%rip), %xmm1
    pxor %xmm2, %xmm2
    maxsd %xmm2, %xmm1
    movsd .one(%rip), %xmm2
    minsd %xmm2, %xmm1
    # f = max(f, fz)
    movsd -80(%rbp), %xmm2
    maxsd %xmm1, %xmm2
    movsd %xmm2, -80(%rbp)
    jmp .flat_end
    
.vel_not_less:
    movsd .one(%rip), %xmm1
    movsd %xmm1, -80(%rbp)
    
.flat_end:
    # m = min(m, f)
    movsd -80(%rbp), %xmm1
    minsd %xmm1, %xmm0
    
    # next ii
    incq -24(%rbp)
    movq -16(%rbp), %rax
    incq %rax
    cmpq %rax, -24(%rbp)
    jle .flat_loop
    
    addq $96, %rsp
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

# reconstruct function
reconstruct:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $88, %rsp
    
    movq %rdi, -8(%rbp)     # q
    movq %rsi, -16(%rbp)    # i
    movsd %xmm0, -24(%rbp)  # f
    movsd %xmm1, -32(%rbp)  # smalldens
    movsd %xmm2, -40(%rbp)  # smallpres
    movq %rdx, -48(%rbp)    # qm
    movq %rcx, -56(%rbp)    # qp
    
    xorl %r12d, %r12d       # v = 0
.rec_loop:
    # Load s0..s4
    movq -8(%rbp), %rax
    movq -16(%rbp), %rcx
    subq $2, %rcx
    imulq $7, %rcx
    addq $28, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movq %r12, %rdx
    shlq $3, %rdx
    movsd (%rax,%rdx), %xmm0  # s0
    movq -8(%rbp), %rax
    movq -16(%rbp), %rcx
    decq %rcx
    imulq $7, %rcx
    addq $28, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd (%rax,%rdx), %xmm1  # s1
    movq -8(%rbp), %rax
    movq -16(%rbp), %rcx
    imulq $7, %rcx
    addq $28, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd (%rax,%rdx), %xmm2  # s2
    movq -8(%rbp), %rax
    movq -16(%rbp), %rcx
    incq %rcx
    imulq $7, %rcx
    addq $28, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd (%rax,%rdx), %xmm3  # s3
    movq -8(%rbp), %rax
    movq -16(%rbp), %rcx
    addq $2, %rcx
    imulq $7, %rcx
    addq $28, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd (%rax,%rdx), %xmm4  # s4
    
    # b1
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    addsd %xmm1, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    addsd %xmm7, %xmm7
    addsd %xmm7, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    addsd %xmm7, %xmm6
    addsd %xmm7, %xmm6
    addsd %xmm7, %xmm6
    mulsd %xmm5, %xmm5
    mulsd .t13_12(%rip), %xmm5
    mulsd %xmm6, %xmm6
    mulsd .p25(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -64(%rbp)
    
    # b2
    movsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    addsd %xmm2, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm5, %xmm5
    mulsd .t13_12(%rip), %xmm5
    mulsd %xmm6, %xmm6
    mulsd .p25(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -72(%rbp)
    
    # b3
    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    addsd %xmm3, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm2, %xmm6
    addsd %xmm6, %xmm6
    addsd %xmm2, %xmm6
    movsd %xmm3, %xmm7
    addsd %xmm7, %xmm7
    addsd %xmm7, %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm5, %xmm5
    mulsd .t13_12(%rip), %xmm5
    mulsd %xmm6, %xmm6
    mulsd .p25(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -80(%rbp)
    
    # tau = |b1 - b3|
    movsd -64(%rbp), %xmm5
    subsd -80(%rbp), %xmm5
    andpd .absmask(%rip), %xmm5
    movsd %xmm5, -88(%rbp)
    
    # b1 = 1 + tau/(b1+1e-36)
    movsd -64(%rbp), %xmm5
    addsd .eps36(%rip), %xmm5
    movsd -88(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd .one(%rip), %xmm6
    movsd %xmm6, -64(%rbp)
    # b2
    movsd -72(%rbp), %xmm5
    addsd .eps36(%rip), %xmm5
    movsd -88(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd .one(%rip), %xmm6
    movsd %xmm6, -72(%rbp)
    # b3
    movsd -80(%rbp), %xmm5
    addsd .eps36(%rip), %xmm5
    movsd -88(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd .one(%rip), %xmm6
    movsd %xmm6, -80(%rbp)
    
    # For up: a1=0.1*b1, a2=0.6*b2, a3=0.3*b3
    movsd -64(%rbp), %xmm5
    mulsd .p1(%rip), %xmm5
    movsd -72(%rbp), %xmm6
    mulsd .p6(%rip), %xmm6
    movsd -80(%rbp), %xmm7
    mulsd .p3(%rip), %xmm7
    addsd %xmm6, %xmm5
    addsd %xmm7, %xmm5
    movsd .one(%rip), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, -96(%rbp)  # inv_up
    
    # up poly
    movsd .t2_6(%rip), %xmm5
    mulsd %xmm0, %xmm5
    movsd .nm7_6(%rip), %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm6, %xmm5
    movsd .t11_6(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    mulsd -64(%rbp), %xmm5
    
    movsd .nm1_6(%rip), %xmm6
    mulsd %xmm1, %xmm6
    movsd .t5_6(%rip), %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm6, %xmm7
    movsd .t2_6(%rip), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm7
    mulsd -72(%rbp), %xmm7
    addsd %xmm7, %xmm5
    
    movsd .t2_6(%rip), %xmm6
    mulsd %xmm2, %xmm6
    movsd .t5_6(%rip), %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm6, %xmm7
    movsd .nm1_6(%rip), %xmm6
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm7
    mulsd -80(%rbp), %xmm7
    addsd %xmm7, %xmm5
    mulsd -96(%rbp), %xmm5
    
    # up = f*up + (1-f)*s2
    movsd -24(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd .one(%rip), %xmm7
    subsd %xmm6, %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm5, -104(%rbp) # up
    
    # For um: a1=0.3*b1, a2=0.6*b2, a3=0.1*b3
    movsd -64(%rbp), %xmm5
    mulsd .p3(%rip), %xmm5
    movsd -72(%rbp), %xmm6
    mulsd .p6(%rip), %xmm6
    movsd -80(%rbp), %xmm7
    mulsd .p1(%rip), %xmm7
    addsd %xmm6, %xmm5
    addsd %xmm7, %xmm5
    movsd .one(%rip), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, -112(%rbp) # inv_um
    
    # um poly
    movsd .nm1_6(%rip), %xmm5
    mulsd %xmm0, %xmm5
    movsd .t5_6(%rip), %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm6, %xmm5
    movsd .t2_6(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    mulsd -64(%rbp), %xmm5
    
    movsd .t2_6(%rip), %xmm6
    mulsd %xmm1, %xmm6
    movsd .t5_6(%rip), %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm6, %xmm7
    movsd .nm1_6(%rip), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm7
    mulsd -72(%rbp), %xmm7
    addsd %xmm7, %xmm5
    
    movsd .t11_6(%rip), %xmm6
    mulsd %xmm2, %xmm6
    movsd .nm7_6(%rip), %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm6, %xmm7
    movsd .t2_6(%rip), %xmm6
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm7
    mulsd -80(%rbp), %xmm7
    addsd %xmm7, %xmm5
    mulsd -112(%rbp), %xmm5
    
    # um = f*um + (1-f)*s2
    movsd -24(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd .one(%rip), %xmm7
    subsd %xmm6, %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm5, -120(%rbp) # um
    
    # if ((up-s2)*(s2-um) <= 0) { up=s2; um=s2; }
    movsd -104(%rbp), %xmm5
    subsd %xmm2, %xmm5
    movsd %xmm2, %xmm6
    subsd -120(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    pxor %xmm6, %xmm6
    comisd %xmm6, %xmm5
    ja .no_fix
    movsd %xmm2, -104(%rbp)
    movsd %xmm2, -120(%rbp)
.no_fix:
    
    # Store qp[v]=up, qm[v]=um
    movq -56(%rbp), %rax
    movq %r12, %rdx
    shlq $3, %rdx
    movsd -104(%rbp), %xmm5
    movsd %xmm5, (%rax,%rdx)
    movq -48(%rbp), %rax
    movsd -120(%rbp), %xmm5
    movsd %xmm5, (%rax,%rdx)
    
    incq %r12
    cmpq $7, %r12
    jl .rec_loop
    
    # Density and pressure clamping for qp and qm
    movq -56(%rbp), %rax
    movsd (%rax), %xmm0
    comisd -32(%rbp), %xmm0
    jae .qp_dens_ok
    movsd -32(%rbp), %xmm0
    movsd %xmm0, (%rax)
.qp_dens_ok:
    movq -56(%rbp), %rax
    movsd 32(%rax), %xmm0
    comisd -40(%rbp), %xmm0
    jae .qp_pres_ok
    movsd -40(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
.qp_pres_ok:
    movq -48(%rbp), %rax
    movsd (%rax), %xmm0
    comisd -32(%rbp), %xmm0
    jae .qm_dens_ok
    movsd -32(%rbp), %xmm0
    movsd %xmm0, (%rax)
.qm_dens_ok:
    movq -48(%rbp), %rax
    movsd 32(%rax), %xmm0
    comisd -40(%rbp), %xmm0
    jae .qm_pres_ok
    movsd -40(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
.qm_pres_ok:
    
    addq $88, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

# riemann function
riemann:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $264, %rsp
    
    movq %rdi, -8(%rbp)     # L
    movq %rsi, -16(%rbp)    # R
    movq %rcx, -24(%rbp)    # hll
    movsd %xmm0, -32(%rbp)  # tiny
    movq %r8, -40(%rbp)     # F
    
    # Load L and R values
    movq -8(%rbp), %rax
    movsd (%rax), %xmm0     # rL
    movsd 8(%rax), %xmm1    # uL
    movsd 32(%rax), %xmm2   # pL
    movq -16(%rbp), %rax
    movsd (%rax), %xmm3     # rR
    movsd 8(%rax), %xmm4    # uR
    movsd 32(%rax), %xmm5   # pR
    movsd %xmm0, -48(%rbp)
    movsd %xmm1, -56(%rbp)
    movsd %xmm2, -64(%rbp)
    movsd %xmm3, -72(%rbp)
    movsd %xmm4, -80(%rbp)
    movsd %xmm5, -88(%rbp)
    
    # Check tiny conditions
    movsd -48(%rbp), %xmm0
    comisd -32(%rbp), %xmm0
    jae .tiny_check1
    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe .tiny_check1
    jmp .set_zero
.tiny_check1:
    movsd -72(%rbp), %xmm0
    comisd -32(%rbp), %xmm0
    jae .tiny_check2
    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe .tiny_check2
    jmp .set_zero
.tiny_check2:
    movsd -64(%rbp), %xmm0
    comisd -32(%rbp), %xmm0
    jae .tiny_check3
    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe .tiny_check3
    jmp .set_zero
.tiny_check3:
    movsd -88(%rbp), %xmm0
    comisd -32(%rbp), %xmm0
    jae .tiny_done
    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe .tiny_done
    jmp .set_zero
.tiny_done:
    jmp .not_zero
    
.set_zero:
    movq -40(%rbp), %rax
    xorl %ecx, %ecx
.zero_loop:
    pxor %xmm0, %xmm0
    movsd %xmm0, (%rax,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl .zero_loop
    jmp .riemann_end
    
.not_zero:
    # cL = sqrt(GAMC*pL/rL)
    movq -8(%rbp), %rax
    movsd 40(%rax), %xmm0
    mulsd -64(%rbp), %xmm0
    divsd -48(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -96(%rbp)
    
    # cR
    movq -16(%rbp), %rax
    movsd 40(%rax), %xmm0
    mulsd -88(%rbp), %xmm0
    divsd -72(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -104(%rbp)
    
    # SL = min(uL-cL, uR-cR)
    movsd -56(%rbp), %xmm0
    subsd -96(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    subsd -104(%rbp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, -112(%rbp)
    
    # SR = max(uL+cL, uR+cR)
    movsd -56(%rbp), %xmm0
    addsd -96(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    addsd -104(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -120(%rbp)
    
    # Compute u2L, u2R
    movq -8(%rbp), %rax
    movsd 8(%rax), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%rax), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rax), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -128(%rbp)
    
    movq -16(%rbp), %rax
    movsd 8(%rax), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%rax), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rax), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -136(%rbp)
    
    # UL
    movsd -48(%rbp), %xmm0
    movsd %xmm0, -144(%rbp)  # UL[0]
    movsd -48(%rbp), %xmm0
    mulsd -56(%rbp), %xmm0
    movsd %xmm0, -152(%rbp)  # UL[1]
    movq -8(%rbp), %rax
    movsd 16(%rax), %xmm0
    mulsd -48(%rbp), %xmm0
    movsd %xmm0, -160(%rbp)  # UL[2]
    movq -8(%rbp), %rax
    movsd 24(%rax), %xmm0
    mulsd -48(%rbp), %xmm0
    movsd %xmm0, -168(%rbp)  # UL[3]
    movsd -128(%rbp), %xmm0
    mulsd .p5(%rip), %xmm0
    mulsd -48(%rbp), %xmm0
    movq -8(%rbp), %rax
    addsd 48(%rax), %xmm0
    movsd %xmm0, -176(%rbp)  # UL[4]
    
    # UR
    movsd -72(%rbp), %xmm0
    movsd %xmm0, -184(%rbp)  # UR[0]
    movsd -72(%rbp), %xmm0
    mulsd -80(%rbp), %xmm0
    movsd %xmm0, -192(%rbp)  # UR[1]
    movq -16(%rbp), %rax
    movsd 16(%rax), %xmm0
    mulsd -72(%rbp), %xmm0
    movsd %xmm0, -200(%rbp)  # UR[2]
    movq -16(%rbp), %rax
    movsd 24(%rax), %xmm0
    mulsd -72(%rbp), %xmm0
    movsd %xmm0, -208(%rbp)  # UR[3]
    movsd -136(%rbp), %xmm0
    mulsd .p5(%rip), %xmm0
    mulsd -72(%rbp), %xmm0
    movq -16(%rbp), %rax
    addsd 48(%rax), %xmm0
    movsd %xmm0, -216(%rbp)  # UR[4]
    
    # FL
    movsd -48(%rbp), %xmm0
    mulsd -56(%rbp), %xmm0
    movsd %xmm0, -224(%rbp)  # FL[0]
    movsd -224(%rbp), %xmm0
    mulsd -56(%rbp), %xmm0
    addsd -64(%rbp), %xmm0
    movsd %xmm0, -232(%rbp)  # FL[1]
    movsd -224(%rbp), %xmm0
    movq -8(%rbp), %rax
    mulsd 16(%rax), %xmm0
    movsd %xmm0, -240(%rbp)  # FL[2]
    movsd -224(%rbp), %xmm0
    movq -8(%rbp), %rax
    mulsd 24(%rax), %xmm0
    movsd %xmm0, -248(%rbp)  # FL[3]
    movsd -176(%rbp), %xmm0
    addsd -64(%rbp), %xmm0
    mulsd -56(%rbp), %xmm0
    movsd %xmm0, -256(%rbp)  # FL[4]
    
    # FR
    movsd -72(%rbp), %xmm0
    mulsd -80(%rbp), %xmm0
    movsd %xmm0, -264(%rbp)  # FR[0]
    movsd -264(%rbp), %xmm0
    mulsd -80(%rbp), %xmm0
    addsd -88(%rbp), %xmm0
    movsd %xmm0, -272(%rbp)  # FR[1]
    movsd -264(%rbp), %xmm0
    movq -16(%rbp), %rax
    mulsd 16(%rax), %xmm0
    movsd %xmm0, -280(%rbp)  # FR[2]
    movsd -264(%rbp), %xmm0
    movq -16(%rbp), %rax
    mulsd 24(%rax), %xmm0
    movsd %xmm0, -288(%rbp)  # FR[3]
    movsd -216(%rbp), %xmm0
    addsd -88(%rbp), %xmm0
    mulsd -80(%rbp), %xmm0
    movsd %xmm0, -296(%rbp)  # FR[4]
    
    # Check hll
    cmpq $0, -24(%rbp)
    je .not_hll
    
    # HLL case
    movsd -112(%rbp), %xmm0
    comisd .zero(%rip), %xmm0
    ja .hll_sl_pos
    movsd -120(%rbp), %xmm0
    comisd .zero(%rip), %xmm0
    jb .hll_sr_neg
    
    # Middle: F = (SR*FL - SL*FR + SR*SL*(UR-UL))/(SR-SL)
    movsd -120(%rbp), %xmm0
    subsd -112(%rbp), %xmm0
    movsd %xmm0, -304(%rbp)
    movq -40(%rbp), %rax
    xorl %ecx, %ecx
.hll_loop:
    movsd -120(%rbp), %xmm0
    mulsd -224(%rbp,%rcx,8), %xmm0
    movsd -112(%rbp), %xmm1
    mulsd -264(%rbp,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
    movsd -120(%rbp), %xmm1
    mulsd -112(%rbp), %xmm1
    movsd -184(%rbp,%rcx,8), %xmm2
    subsd -144(%rbp,%rcx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    divsd -304(%rbp), %xmm0
    movsd %xmm0, (%rax,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl .hll_loop
    jmp .riemann_end
    
.hll_sl_pos:
    # SL > 0: F = FL
    movq -40(%rbp), %rax
    movsd -224(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -232(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -240(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -248(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -256(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    jmp .riemann_end
    
.hll_sr_neg:
    # SR < 0: F = FR
    movq -40(%rbp), %rax
    movsd -264(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -272(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -280(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -288(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -296(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    jmp .riemann_end
    
.not_hll:
    # Non-HLL
    movsd -112(%rbp), %xmm0
    comisd .zero(%rip), %xmm0
    jae .nonhll_sl_nonneg
    
    # Compute qs
    movsd -72(%rbp), %xmm0
    mulsd -80(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    subsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -48(%rbp), %xmm1
    mulsd -56(%rbp), %xmm2
    movsd -112(%rbp), %xmm3
    subsd -56(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm0
    addsd -64(%rbp), %xmm0
    subsd -88(%rbp), %xmm0
    movsd -72(%rbp), %xmm1
    movsd -120(%rbp), %xmm2
    subsd -80(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -48(%rbp), %xmm2
    movsd -112(%rbp), %xmm3
    subsd -56(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -312(%rbp)
    
    # ps
    movsd -48(%rbp), %xmm0
    movsd -112(%rbp), %xmm1
    subsd -56(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -312(%rbp), %xmm1
    subsd -56(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    addsd -64(%rbp), %xmm0
    movsd %xmm0, -320(%rbp)
    
    # if qs >= 0
    movsd -312(%rbp), %xmm0
    comisd .zero(%rip), %xmm0
    jb .qs_neg
    
    # qs >= 0: use L side
    movsd -112(%rbp), %xmm0
    movsd %xmm0, -328(%rbp)  # S
    
    # US[0] = UL[0]*nL/dL
    movsd -144(%rbp), %xmm0
    movsd -112(%rbp), %xmm1
    subsd -56(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -112(%rbp), %xmm1
    subsd -312(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -336(%rbp)
    # US[1]
    mulsd -312(%rbp), %xmm0
    movsd %xmm0, -344(%rbp)
    # US[2]
    movsd -160(%rbp), %xmm0
    movsd -112(%rbp), %xmm1
    subsd -56(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -112(%rbp), %xmm1
    subsd -312(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -352(%rbp)
    # US[3]
    movsd -168(%rbp), %xmm0
    movsd -112(%rbp), %xmm1
    subsd -56(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -112(%rbp), %xmm1
    subsd -312(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -360(%rbp)
    # US[4]
    movsd -176(%rbp), %xmm0
    movsd -112(%rbp), %xmm1
    subsd -56(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -112(%rbp), %xmm1
    subsd -312(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd -320(%rbp), %xmm1
    mulsd -312(%rbp), %xmm1
    movsd -64(%rbp), %xmm2
    mulsd -56(%rbp), %xmm2
    subsd %xmm2, %xmm1
    movsd -112(%rbp), %xmm2
    subsd -312(%rbp), %xmm2
    divsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -368(%rbp)
    
    leaq -144(%rbp), %r12   # U
    leaq -224(%rbp), %r13   # FF
    leaq -336(%rbp), %r14   # US
    jmp .riemann_update
    
.qs_neg:
    # Check SR >= 0
    movsd -120(%rbp), %xmm0
    comisd .zero(%rip), %xmm0
    jb .sr_neg
    
    # Use R side
    movsd -120(%rbp), %xmm0
    movsd %xmm0, -328(%rbp)
    
    movsd -184(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    subsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -120(%rbp), %xmm1
    subsd -312(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -336(%rbp)
    mulsd -312(%rbp), %xmm0
    movsd %xmm0, -344(%rbp)
    
    movsd -200(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    subsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -120(%rbp), %xmm1
    subsd -312(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -352(%rbp)
    
    movsd -208(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    subsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -120(%rbp), %xmm1
    subsd -312(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -360(%rbp)
    
    movsd -216(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    subsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -120(%rbp), %xmm1
    subsd -312(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd -320(%rbp), %xmm1
    mulsd -312(%rbp), %xmm1
    movsd -88(%rbp), %xmm2
    mulsd -80(%rbp), %xmm2
    subsd %xmm2, %xmm1
    movsd -120(%rbp), %xmm2
    subsd -312(%rbp), %xmm2
    divsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -368(%rbp)
    
    leaq -184(%rbp), %r12
    leaq -264(%rbp), %r13
    leaq -336(%rbp), %r14
    jmp .riemann_update
    
.sr_neg:
    # F = FR
    movq -40(%rbp), %rax
    movsd -264(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -272(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -280(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -288(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -296(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    jmp .riemann_end
    
.nonhll_sl_nonneg:
    # SL >= 0: F = FL
    movq -40(%rbp), %rax
    movsd -224(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -232(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -240(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -248(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -256(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    jmp .riemann_end
    
.riemann_update:
    movq -40(%rbp), %r15
    xorl %ecx, %ecx
.update_loop:
    movsd (%r13,%rcx,8), %xmm0
    movsd -328(%rbp), %xmm1
    movsd (%r14,%rcx,8), %xmm2
    subsd (%r12,%rcx,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, (%r15,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl .update_loop
    
.riemann_end:
    addq $264, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.one: .double 1.0
.zero: .double 0.0
.p5: .double 0.5
.p1: .double 0.1
.p3: .double 0.3
.p6: .double 0.6
.p75: .double 0.75
.p85: .double 0.85
.p10: .double 0.10
.p25: .double 0.25
.p50: .double 0.50
.t13_12: .double 1.0833333333333333
.eps99: .double 1e-99
.eps36: .double 1e-36
.absmask: .quad 0x7fffffffffffffff
.t2_6: .double 0.3333333333333333
.t5_6: .double 0.8333333333333334
.t11_6: .double 1.8333333333333333
.nm1_6: .double -0.16666666666666666
.nm7_6: .double -1.1666666666666667

.section .note.GNU-stack,"",@progbits
