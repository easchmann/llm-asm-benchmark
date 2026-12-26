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
    subq $720, %rsp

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

    # arrays: prevp[7] at -80, qm[7] at -136, qp[7] at -192

    # Loop c from -1 to n
    movq $-1, %r15           # c

.loop_c:
    # Save c
    movq %r15, -200(%rbp)

    # Compute flattening(q, c) inline
    # m = 1.0
    movsd .one(%rip), %xmm0
    movsd %xmm0, -208(%rbp)  # m

    # ii = c - 1
    movq %r15, %rax
    decq %rax
    movq %rax, -216(%rbp)    # ii

.flat_loop:
    # dp = Q(ii+1,PRES) - Q(ii-1,PRES)
    movq -16(%rbp), %rax
    movq -216(%rbp), %rcx
    incq %rcx
    imulq $7, %rcx
    addq $28, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd 32(%rax), %xmm1

    movq -16(%rbp), %rax
    movq -216(%rbp), %rcx
    decq %rcx
    imulq $7, %rcx
    addq $28, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd 32(%rax), %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm1, -224(%rbp)  # dp

    # dp2 = Q(ii+2,PRES) - Q(ii-2,PRES)
    movq -16(%rbp), %rax
    movq -216(%rbp), %rcx
    addq $2, %rcx
    imulq $7, %rcx
    addq $28, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd 32(%rax), %xmm1

    movq -16(%rbp), %rax
    movq -216(%rbp), %rcx
    subq $2, %rcx
    imulq $7, %rcx
    addq $28, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd 32(%rax), %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm1, -232(%rbp)  # dp2

    # ad = |dp|, ad2 = |dp2|
    movsd -224(%rbp), %xmm1
    andpd .absmask(%rip), %xmm1
    movsd %xmm1, -240(%rbp)  # ad

    movsd -232(%rbp), %xmm1
    andpd .absmask(%rip), %xmm1
    movsd %xmm1, -248(%rbp)  # ad2

    # beta = ad / max(ad2, 1e-99)
    movsd -248(%rbp), %xmm1
    comisd .eps99(%rip), %xmm1
    ja .ad2_ok
    movsd .eps99(%rip), %xmm1
.ad2_ok:
    movsd -240(%rbp), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, -256(%rbp)  # beta

    # z = ad / (Q(ii,GAMC) * Q(ii,PRES))
    movq -16(%rbp), %rax
    movq -216(%rbp), %rcx
    imulq $7, %rcx
    addq $28, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd 40(%rax), %xmm1
    movsd 32(%rax), %xmm2
    mulsd %xmm2, %xmm1
    movsd -240(%rbp), %xmm2
    divsd %xmm1, %xmm2
    movsd %xmm2, -264(%rbp)  # z

    # f = clamp((0.85 - beta) / 0.10)
    movsd .p85(%rip), %xmm1
    subsd -256(%rbp), %xmm1
    divsd .p10(%rip), %xmm1
    pxor %xmm2, %xmm2
    maxsd %xmm2, %xmm1
    movsd .one(%rip), %xmm2
    minsd %xmm2, %xmm1
    movsd %xmm1, -272(%rbp)  # f

    # if Q(ii+1,VELX) < Q(ii-1,VELX)
    movq -16(%rbp), %rax
    movq -216(%rbp), %rcx
    incq %rcx
    imulq $7, %rcx
    addq $28, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd 8(%rax), %xmm1

    movq -16(%rbp), %rax
    movq -216(%rbp), %rcx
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
    subsd -264(%rbp), %xmm1
    divsd .p50(%rip), %xmm1
    pxor %xmm2, %xmm2
    maxsd %xmm2, %xmm1
    movsd .one(%rip), %xmm2
    minsd %xmm2, %xmm1

    # f = max(f, fz)
    movsd -272(%rbp), %xmm2
    maxsd %xmm1, %xmm2
    movsd %xmm2, -272(%rbp)
    jmp .flat_end

.vel_not_less:
    movsd .one(%rip), %xmm1
    movsd %xmm1, -272(%rbp)

.flat_end:
    # m = min(m, f)
    movsd -272(%rbp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, -208(%rbp)

    # next ii
    incq -216(%rbp)
    movq %r15, %rax
    incq %rax
    cmpq %rax, -216(%rbp)
    jle .flat_loop

    # f = m
    movsd -208(%rbp), %xmm0
    movsd %xmm0, -208(%rbp)  # f

    # Call reconstruct inline
    # store f to local
    # loop v from 0 to 6
    xorl %r12d, %r12d       # v = 0
.rec_loop:
    # Load s0..s4
    movq -16(%rbp), %rax
    movq %r15, %rcx
    subq $2, %rcx
    imulq $7, %rcx
    addq $28, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movq %r12, %rdx
    shlq $3, %rdx
    movsd (%rax,%rdx), %xmm0  # s0

    movq -16(%rbp), %rax
    movq %r15, %rcx
    decq %rcx
    imulq $7, %rcx
    addq $28, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd (%rax,%rdx), %xmm1  # s1

    movq -16(%rbp), %rax
    movq %r15, %rcx
    imulq $7, %rcx
    addq $28, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd (%rax,%rdx), %xmm2  # s2

    movq -16(%rbp), %rax
    movq %r15, %rcx
    incq %rcx
    imulq $7, %rcx
    addq $28, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd (%rax,%rdx), %xmm3  # s3

    movq -16(%rbp), %rax
    movq %r15, %rcx
    addq $2, %rcx
    imulq $7, %rcx
    addq $28, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd (%rax,%rdx), %xmm4  # s4

    # b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    addsd %xmm1, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    mulsd .t13_12(%rip), %xmm5

    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    addsd %xmm7, %xmm7
    addsd %xmm7, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    addsd %xmm7, %xmm6
    addsd %xmm7, %xmm6
    addsd %xmm7, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .p25(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -280(%rbp)  # b1

    # b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2
    movsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    addsd %xmm2, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    mulsd .t13_12(%rip), %xmm5

    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .p25(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -288(%rbp)  # b2

    # b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2
    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    addsd %xmm3, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    mulsd .t13_12(%rip), %xmm5

    movsd %xmm2, %xmm6
    addsd %xmm6, %xmm6
    addsd %xmm2, %xmm6
    movsd %xmm3, %xmm7
    addsd %xmm7, %xmm7
    addsd %xmm7, %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .p25(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -296(%rbp)  # b3

    # tau = |b1 - b3|
    movsd -280(%rbp), %xmm5
    subsd -296(%rbp), %xmm5
    andpd .absmask(%rip), %xmm5
    movsd %xmm5, -304(%rbp)  # tau

    # b1 = 1 + tau/(b1+1e-36)
    movsd -280(%rbp), %xmm5
    addsd .eps36(%rip), %xmm5
    movsd -304(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd .one(%rip), %xmm6
    movsd %xmm6, -280(%rbp)

    # b2 = 1 + tau/(b2+1e-36)
    movsd -288(%rbp), %xmm5
    addsd .eps36(%rip), %xmm5
    movsd -304(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd .one(%rip), %xmm6
    movsd %xmm6, -288(%rbp)

    # b3 = 1 + tau/(b3+1e-36)
    movsd -296(%rbp), %xmm5
    addsd .eps36(%rip), %xmm5
    movsd -304(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd .one(%rip), %xmm6
    movsd %xmm6, -296(%rbp)

    # up: a1=0.1*b1, a2=0.6*b2, a3=0.3*b3
    movsd -280(%rbp), %xmm5
    mulsd .p1(%rip), %xmm5
    movsd -288(%rbp), %xmm6
    mulsd .p6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd -296(%rbp), %xmm6
    mulsd .p3(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd .one(%rip), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, -312(%rbp)  # inv_up

    # up_poly = a1*(2/6*s0-7/6*s1+11/6*s2)
    movsd .t2_6(%rip), %xmm5
    mulsd %xmm0, %xmm5
    movsd .nm7_6(%rip), %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm6, %xmm5
    movsd .t11_6(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    mulsd -280(%rbp), %xmm5

    # + a2*(-1/6*s1+5/6*s2+2/6*s3)
    movsd .nm1_6(%rip), %xmm6
    mulsd %xmm1, %xmm6
    movsd .t5_6(%rip), %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6
    movsd .t2_6(%rip), %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm6
    mulsd -288(%rbp), %xmm6
    addsd %xmm6, %xmm5

    # + a3*(2/6*s2+5/6*s3-1/6*s4)
    movsd .t2_6(%rip), %xmm6
    mulsd %xmm2, %xmm6
    movsd .t5_6(%rip), %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm6
    movsd .nm1_6(%rip), %xmm7
    mulsd %xmm4, %xmm7
    addsd %xmm7, %xmm6
    mulsd -296(%rbp), %xmm6
    addsd %xmm6, %xmm5

    # multiply by inv_up
    mulsd -312(%rbp), %xmm5

    # up = f*up + (1-f)*s2
    movsd -208(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd .one(%rip), %xmm7
    subsd %xmm6, %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm5, -320(%rbp)  # up

    # um: a1=0.3*b1, a2=0.6*b2, a3=0.1*b3
    movsd -280(%rbp), %xmm5
    mulsd .p3(%rip), %xmm5
    movsd -288(%rbp), %xmm6
    mulsd .p6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd -296(%rbp), %xmm6
    mulsd .p1(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd .one(%rip), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, -328(%rbp)  # inv_um

    # um_poly = a1*(-1/6*s0+5/6*s1+2/6*s2)
    movsd .nm1_6(%rip), %xmm5
    mulsd %xmm0, %xmm5
    movsd .t5_6(%rip), %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm6, %xmm5
    movsd .t2_6(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    mulsd -280(%rbp), %xmm5

    # + a2*(2/6*s1+5/6*s2-1/6*s3)
    movsd .t2_6(%rip), %xmm6
    mulsd %xmm1, %xmm6
    movsd .t5_6(%rip), %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6
    movsd .nm1_6(%rip), %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm6
    mulsd -288(%rbp), %xmm6
    addsd %xmm6, %xmm5

    # + a3*(11/6*s2-7/6*s3+2/6*s4)
    movsd .t11_6(%rip), %xmm6
    mulsd %xmm2, %xmm6
    movsd .nm7_6(%rip), %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm6
    movsd .t2_6(%rip), %xmm7
    mulsd %xmm4, %xmm7
    addsd %xmm7, %xmm6
    mulsd -296(%rbp), %xmm6
    addsd %xmm6, %xmm5

    # multiply by inv_um
    mulsd -328(%rbp), %xmm5

    # um = f*um + (1-f)*s2
    movsd -208(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd .one(%rip), %xmm7
    subsd %xmm6, %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm5, -336(%rbp)  # um

    # if ((up-s2)*(s2-um) <= 0) { up=s2; um=s2; }
    movsd -320(%rbp), %xmm5
    subsd %xmm2, %xmm5
    movsd %xmm2, %xmm6
    subsd -336(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    pxor %xmm7, %xmm7
    comisd %xmm7, %xmm5
    ja .no_fix
    movsd %xmm2, -320(%rbp)
    movsd %xmm2, -336(%rbp)
.no_fix:

    # Store qp[v]=up, qm[v]=um
    leaq -192(%rbp), %rax
    movsd -320(%rbp), %xmm5
    movsd %xmm5, (%rax,%rdx)
    leaq -136(%rbp), %rax
    movsd -336(%rbp), %xmm5
    movsd %xmm5, (%rax,%rdx)

    incq %r12
    cmpq $7, %r12
    jl .rec_loop

    # Density and pressure clamping for qp and qm
    leaq -192(%rbp), %rax
    movsd (%rax), %xmm0
    comisd -48(%rbp), %xmm0
    jae .qp_dens_ok
    movsd -48(%rbp), %xmm0
    movsd %xmm0, (%rax)
.qp_dens_ok:
    leaq -192(%rbp), %rax
    movsd 32(%rax), %xmm0
    comisd -56(%rbp), %xmm0
    jae .qp_pres_ok
    movsd -56(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
.qp_pres_ok:
    leaq -136(%rbp), %rax
    movsd (%rax), %xmm0
    comisd -48(%rbp), %xmm0
    jae .qm_dens_ok
    movsd -48(%rbp), %xmm0
    movsd %xmm0, (%rax)
.qm_dens_ok:
    leaq -136(%rbp), %rax
    movsd 32(%rax), %xmm0
    comisd -56(%rbp), %xmm0
    jae .qm_pres_ok
    movsd -56(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
.qm_pres_ok:

    # Restore c
    movq -200(%rbp), %r15

    # if c >= 0
    cmpq $0, %r15
    jl .skip_flux

    # Compute face index and flux pointer
    movq %r15, %rax
    imulq $5, %rax
    addq -72(%rbp), %rax
    movq %rax, -344(%rbp)    # F

    # Compute a = &Q(c-1,0), b = &Q(c,0)
    movq %r15, %rax
    decq %rax
    imulq $7, %rax
    addq $28, %rax
    shlq $3, %rax
    addq -16(%rbp), %rax
    movq %rax, -352(%rbp)    # a

    movq %r15, %rax
    imulq $7, %rax
    addq $28, %rax
    shlq $3, %rax
    addq -16(%rbp), %rax
    movq %rax, -360(%rbp)    # b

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

    # riemann inline (simplified for fixed L=prevp, R=qm, F=flux)
    # Load L and R values
    leaq -80(%rbp), %rax
    movsd (%rax), %xmm0     # rL
    movsd 8(%rax), %xmm1    # uL
    movsd 32(%rax), %xmm2   # pL
    leaq -136(%rbp), %rax
    movsd (%rax), %xmm3     # rR
    movsd 8(%rax), %xmm4    # uR
    movsd 32(%rax), %xmm5   # pR
    movsd %xmm0, -368(%rbp)
    movsd %xmm1, -376(%rbp)
    movsd %xmm2, -384(%rbp)
    movsd %xmm3, -392(%rbp)
    movsd %xmm4, -400(%rbp)
    movsd %xmm5, -408(%rbp)

    # Check tiny conditions
    movsd -368(%rbp), %xmm0
    movsd -40(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jae .tiny_check1
    pxor %xmm2, %xmm2
    comisd %xmm2, %xmm0
    jbe .tiny_check1
    jmp .set_zero
.tiny_check1:
    movsd -392(%rbp), %xmm0
    comisd %xmm1, %xmm0
    jae .tiny_check2
    pxor %xmm2, %xmm2
    comisd %xmm2, %xmm0
    jbe .tiny_check2
    jmp .set_zero
.tiny_check2:
    movsd -384(%rbp), %xmm0
    comisd %xmm1, %xmm0
    jae .tiny_check3
    pxor %xmm2, %xmm2
    comisd %xmm2, %xmm0
    jbe .tiny_check3
    jmp .set_zero
.tiny_check3:
    movsd -408(%rbp), %xmm0
    comisd %xmm1, %xmm0
    jae .tiny_done
    pxor %xmm2, %xmm2
    comisd %xmm2, %xmm0
    jbe .tiny_done
    jmp .set_zero
.tiny_done:
    jmp .not_zero

.set_zero:
    movq -344(%rbp), %rax
    xorl %ecx, %ecx
.zero_loop:
    pxor %xmm0, %xmm0
    movsd %xmm0, (%rax,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl .zero_loop
    jmp .after_riemann

.not_zero:
    # cL = sqrt(GAMC*pL/rL)
    leaq -80(%rbp), %rax
    movsd 40(%rax), %xmm0
    mulsd -384(%rbp), %xmm0
    divsd -368(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -416(%rbp)

    # cR
    leaq -136(%rbp), %rax
    movsd 40(%rax), %xmm0
    mulsd -408(%rbp), %xmm0
    divsd -392(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -424(%rbp)

    # SL = min(uL-cL, uR-cR)
    movsd -376(%rbp), %xmm0
    subsd -416(%rbp), %xmm0
    movsd -400(%rbp), %xmm1
    subsd -424(%rbp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, -432(%rbp)

    # SR = max(uL+cL, uR+cR)
    movsd -376(%rbp), %xmm0
    addsd -416(%rbp), %xmm0
    movsd -400(%rbp), %xmm1
    addsd -424(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -440(%rbp)

    # u2L
    leaq -80(%rbp), %rax
    movsd 8(%rax), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%rax), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rax), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -448(%rbp)

    # u2R
    leaq -136(%rbp), %rax
    movsd 8(%rax), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%rax), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rax), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -456(%rbp)

    # UL
    movsd -368(%rbp), %xmm0
    movsd %xmm0, -464(%rbp)  # UL[0]
    movsd -368(%rbp), %xmm0
    mulsd -376(%rbp), %xmm0
    movsd %xmm0, -472(%rbp)  # UL[1]
    leaq -80(%rbp), %rax
    movsd 16(%rax), %xmm0
    mulsd -368(%rbp), %xmm0
    movsd %xmm0, -480(%rbp)  # UL[2]
    leaq -80(%rbp), %rax
    movsd 24(%rax), %xmm0
    mulsd -368(%rbp), %xmm0
    movsd %xmm0, -488(%rbp)  # UL[3]
    movsd -448(%rbp), %xmm0
    mulsd .p5(%rip), %xmm0
    mulsd -368(%rbp), %xmm0
    leaq -80(%rbp), %rax
    addsd 48(%rax), %xmm0
    movsd %xmm0, -496(%rbp)  # UL[4]

    # UR
    movsd -392(%rbp), %xmm0
    movsd %xmm0, -504(%rbp)  # UR[0]
    movsd -392(%rbp), %xmm0
    mulsd -400(%rbp), %xmm0
    movsd %xmm0, -512(%rbp)  # UR[1]
    leaq -136(%rbp), %rax
    movsd 16(%rax), %xmm0
    mulsd -392(%rbp), %xmm0
    movsd %xmm0, -520(%rbp)  # UR[2]
    leaq -136(%rbp), %rax
    movsd 24(%rax), %xmm0
    mulsd -392(%rbp), %xmm0
    movsd %xmm0, -528(%rbp)  # UR[3]
    movsd -456(%rbp), %xmm0
    mulsd .p5(%rip), %xmm0
    mulsd -392(%rbp), %xmm0
    leaq -136(%rbp), %rax
    addsd 48(%rax), %xmm0
    movsd %xmm0, -536(%rbp)  # UR[4]

    # FL
    movsd -368(%rbp), %xmm0
    mulsd -376(%rbp), %xmm0
    movsd %xmm0, -544(%rbp)  # FL[0]
    movsd -544(%rbp), %xmm0
    mulsd -376(%rbp), %xmm0
    addsd -384(%rbp), %xmm0
    movsd %xmm0, -552(%rbp)  # FL[1]
    movsd -544(%rbp), %xmm0
    leaq -80(%rbp), %rax
    mulsd 16(%rax), %xmm0
    movsd %xmm0, -560(%rbp)  # FL[2]
    movsd -544(%rbp), %xmm0
    leaq -80(%rbp), %rax
    mulsd 24(%rax), %xmm0
    movsd %xmm0, -568(%rbp)  # FL[3]
    movsd -496(%rbp), %xmm0
    addsd -384(%rbp), %xmm0
    mulsd -376(%rbp), %xmm0
    movsd %xmm0, -576(%rbp)  # FL[4]

    # FR
    movsd -392(%rbp), %xmm0
    mulsd -400(%rbp), %xmm0
    movsd %xmm0, -584(%rbp)  # FR[0]
    movsd -584(%rbp), %xmm0
    mulsd -400(%rbp), %xmm0
    addsd -408(%rbp), %xmm0
    movsd %xmm0, -592(%rbp)  # FR[1]
    movsd -584(%rbp), %xmm0
    leaq -136(%rbp), %rax
    mulsd 16(%rax), %xmm0
    movsd %xmm0, -600(%rbp)  # FR[2]
    movsd -584(%rbp), %xmm0
    leaq -136(%rbp), %rax
    mulsd 24(%rax), %xmm0
    movsd %xmm0, -608(%rbp)  # FR[3]
    movsd -536(%rbp), %xmm0
    addsd -408(%rbp), %xmm0
    mulsd -400(%rbp), %xmm0
    movsd %xmm0, -616(%rbp)  # FR[4]

    # Check hll
    cmpq $0, %r9
    je .not_hll

    # HLL case
    movsd -432(%rbp), %xmm0
    comisd .zero(%rip), %xmm0
    ja .hll_sl_pos
    movsd -440(%rbp), %xmm0
    comisd .zero(%rip), %xmm0
    jb .hll_sr_neg

    # Middle: F = (SR*FL - SL*FR + SR*SL*(UR-UL))/(SR-SL)
    movsd -440(%rbp), %xmm0
    subsd -432(%rbp), %xmm0
    movsd %xmm0, -624(%rbp)
    movq -344(%rbp), %rax
    xorl %ecx, %ecx
.hll_loop:
    movsd -440(%rbp), %xmm0
    mulsd -544(%rbp,%rcx,8), %xmm0
    movsd -432(%rbp), %xmm1
    mulsd -584(%rbp,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
    movsd -440(%rbp), %xmm1
    mulsd -432(%rbp), %xmm1
    movsd -504(%rbp,%rcx,8), %xmm2
    subsd -464(%rbp,%rcx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    divsd -624(%rbp), %xmm0
    movsd %xmm0, (%rax,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl .hll_loop
    jmp .after_riemann

.hll_sl_pos:
    movq -344(%rbp), %rax
    movsd -544(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -552(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -560(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -568(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -576(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    jmp .after_riemann

.hll_sr_neg:
    movq -344(%rbp), %rax
    movsd -584(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -592(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -600(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -608(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -616(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    jmp .after_riemann

.not_hll:
    movsd -432(%rbp), %xmm0
    comisd .zero(%rip), %xmm0
    jae .nonhll_sl_nonneg

    # qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL-pR) / (rR*(SR-uR) - rL*(SL-uL))
    movsd -392(%rbp), %xmm0
    mulsd -400(%rbp), %xmm0
    movsd -440(%rbp), %xmm1
    subsd -400(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -368(%rbp), %xmm1
    mulsd -376(%rbp), %xmm1
    movsd -432(%rbp), %xmm2
    subsd -376(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    addsd -384(%rbp), %xmm0
    subsd -408(%rbp), %xmm0

    movsd -392(%rbp), %xmm1
    movsd -440(%rbp), %xmm2
    subsd -400(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -368(%rbp), %xmm2
    movsd -432(%rbp), %xmm3
    subsd -376(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -632(%rbp)  # qs

    # ps
    movsd -368(%rbp), %xmm0
    movsd -432(%rbp), %xmm1
    subsd -376(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -632(%rbp), %xmm1
    subsd -376(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    addsd -384(%rbp), %xmm0
    movsd %xmm0, -640(%rbp)  # ps

    # if qs >= 0
    movsd -632(%rbp), %xmm0
    comisd .zero(%rip), %xmm0
    jb .qs_neg

    # qs >= 0: use L side
    movsd -432(%rbp), %xmm0
    movsd %xmm0, -648(%rbp)  # S

    # US[0..4]
    movsd -464(%rbp), %xmm0
    movsd -432(%rbp), %xmm1
    subsd -376(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -432(%rbp), %xmm1
    subsd -632(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -656(%rbp)
    mulsd -632(%rbp), %xmm0
    movsd %xmm0, -664(%rbp)

    movsd -480(%rbp), %xmm0
    movsd -432(%rbp), %xmm1
    subsd -376(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -432(%rbp), %xmm1
    subsd -632(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -672(%rbp)

    movsd -488(%rbp), %xmm0
    movsd -432(%rbp), %xmm1
    subsd -376(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -432(%rbp), %xmm1
    subsd -632(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -680(%rbp)

    movsd -496(%rbp), %xmm0
    movsd -432(%rbp), %xmm1
    subsd -376(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -432(%rbp), %xmm1
    subsd -632(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd -640(%rbp), %xmm1
    mulsd -632(%rbp), %xmm1
    movsd -384(%rbp), %xmm2
    mulsd -376(%rbp), %xmm2
    subsd %xmm2, %xmm1
    movsd -432(%rbp), %xmm2
    subsd -632(%rbp), %xmm2
    divsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -688(%rbp)

    leaq -464(%rbp), %r12   # U
    leaq -544(%rbp), %r13   # FF
    leaq -656(%rbp), %r14   # US
    jmp .riemann_update

.qs_neg:
    movsd -440(%rbp), %xmm0
    comisd .zero(%rip), %xmm0
    jb .sr_neg

    # Use R side
    movsd -440(%rbp), %xmm0
    movsd %xmm0, -648(%rbp)

    movsd -504(%rbp), %xmm0
    movsd -440(%rbp), %xmm1
    subsd -400(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -440(%rbp), %xmm1
    subsd -632(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -656(%rbp)
    mulsd -632(%rbp), %xmm0
    movsd %xmm0, -664(%rbp)

    movsd -520(%rbp), %xmm0
    movsd -440(%rbp), %xmm1
    subsd -400(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -440(%rbp), %xmm1
    subsd -632(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -672(%rbp)

    movsd -528(%rbp), %xmm0
    movsd -440(%rbp), %xmm1
    subsd -400(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -440(%rbp), %xmm1
    subsd -632(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -680(%rbp)

    movsd -536(%rbp), %xmm0
    movsd -440(%rbp), %xmm1
    subsd -400(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -440(%rbp), %xmm1
    subsd -632(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd -640(%rbp), %xmm1
    mulsd -632(%rbp), %xmm1
    movsd -408(%rbp), %xmm2
    mulsd -400(%rbp), %xmm2
    subsd %xmm2, %xmm1
    movsd -440(%rbp), %xmm2
    subsd -632(%rbp), %xmm2
    divsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -688(%rbp)

    leaq -504(%rbp), %r12
    leaq -584(%rbp), %r13
    leaq -656(%rbp), %r14
    jmp .riemann_update

.sr_neg:
    movq -344(%rbp), %rax
    movsd -584(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -592(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -600(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -608(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -616(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    jmp .after_riemann

.nonhll_sl_nonneg:
    movq -344(%rbp), %rax
    movsd -544(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -552(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -560(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -568(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -576(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    jmp .after_riemann

.riemann_update:
    movq -344(%rbp), %r15
    xorl %ecx, %ecx
.update_loop:
    movsd (%r13,%rcx,8), %xmm0
    movsd -648(%rbp), %xmm1
    movsd (%r14,%rcx,8), %xmm2
    subsd (%r12,%rcx,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, (%r15,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl .update_loop

.after_riemann:
    # Artificial viscosity
    movq -352(%rbp), %rax    # a
    movq -360(%rbp), %rbx    # b
    movsd 8(%rax), %xmm0     # a[VELX]
    movsd 8(%rbx), %xmm1     # b[VELX]
    subsd %xmm1, %xmm0
    pxor %xmm1, %xmm1
    maxsd %xmm1, %xmm0       # max(0, diff)
    mulsd -64(%rbp), %xmm0   # cvisc * diff
    movsd %xmm0, -696(%rbp)  # avisc

    # ea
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
    movsd %xmm1, -704(%rbp)  # ea

    # eb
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
    movsd %xmm1, -712(%rbp)  # eb

    # Update F with artificial viscosity
    movq -344(%rbp), %rax    # F
    movsd -696(%rbp), %xmm7  # avisc

    # F[0]
    movsd (%rax), %xmm0
    movq -352(%rbp), %rcx
    movsd (%rcx), %xmm1
    movq -360(%rbp), %rdx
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
    movsd -704(%rbp), %xmm1
    movsd -712(%rbp), %xmm2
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
    addq $720, %rsp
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
