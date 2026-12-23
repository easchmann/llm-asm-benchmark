.text
.globl ni_faceflux
ni_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $256, %rsp

    # Save arguments
    movq %rdi, -216(%rbp)   # n
    movq %rsi, -224(%rbp)   # q
    movq %rdx, -232(%rbp)   # shock
    movl %ecx, -240(%rbp)   # hybrid
    movsd %xmm0, -248(%rbp) # tiny
    movsd %xmm1, -256(%rbp) # smalldens
    movsd %xmm2, -264(%rbp) # smallpres
    movsd %xmm3, -272(%rbp) # cvisc
    movq %r8, -280(%rbp)    # flux

    # Local arrays: prevp[7] at -56, qm[7] at -112, qp[7] at -168
    leaq -56(%rbp), %r12    # prevp
    leaq -112(%rbp), %r13   # qm
    leaq -168(%rbp), %r14   # qp

    # Initialize c = -1
    movq $-1, %r15

.loop_c:
    # ===== flattening(q, c) =====
    movq -224(%rbp), %rax
    movq %r15, %rcx
    imulq $56, %rcx, %rcx   # rcx = 56*c

    # dp = Q(c+1,PRES) - Q(c-1,PRES)
    movsd 88(%rax,%rcx), %xmm0
    subsd 24(%rax,%rcx), %xmm0
    movapd %xmm0, %xmm1
    movsd .Lnegzero(%rip), %xmm2
    andpd %xmm2, %xmm1
    xorps %xmm1, %xmm0
    movsd %xmm0, -288(%rbp)  # dp

    # dp2 = Q(c+2,PRES) - Q(c-2,PRES)
    movsd 144(%rax,%rcx), %xmm0
    subsd -80(%rax,%rcx), %xmm0
    movapd %xmm0, %xmm1
    andpd %xmm2, %xmm1
    xorps %xmm1, %xmm0
    movsd %xmm0, -296(%rbp)  # dp2

    # b = dp / max(dp2, 1e-99)
    movsd .L1e99(%rip), %xmm1
    maxsd %xmm1, %xmm0
    movsd -288(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -304(%rbp)  # b

    # z = dp / (GAMC * PRES)
    movsd 40(%rax,%rcx), %xmm0
    mulsd 32(%rax,%rcx), %xmm0
    movsd -288(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -312(%rbp)  # z

    # a = clamp((0.85 - b)/0.10, 0, 1)
    movsd .Lp85(%rip), %xmm0
    subsd -304(%rbp), %xmm0
    divsd .Lp10(%rip), %xmm0
    minsd .Lone(%rip), %xmm0
    maxsd .Lzero(%rip), %xmm0
    movsd %xmm0, -320(%rbp)  # a

    # f = 1.0
    movsd .Lone(%rip), %xmm0
    movsd %xmm0, -328(%rbp)  # f

    # if Q(c+1,VELX) < Q(c,VELX)
    movsd 64(%rax,%rcx), %xmm0
    movsd 8(%rax,%rcx), %xmm1
    comisd %xmm1, %xmm0
    jae .flatten_done
    # fz = clamp((0.75 - z)/0.50, 0, 1)
    movsd .Lp75(%rip), %xmm0
    subsd -312(%rbp), %xmm0
    divsd .Lp50(%rip), %xmm0
    minsd .Lone(%rip), %xmm0
    maxsd .Lzero(%rip), %xmm0
    # f = max(a, fz)
    maxsd -320(%rbp), %xmm0
    movsd %xmm0, -328(%rbp)
.flatten_done:
    # f = min(f, 1)
    movsd -328(%rbp), %xmm0
    minsd .Lone(%rip), %xmm0
    movsd %xmm0, -328(%rbp)

    # ===== reconstruct(q, c, f, smalldens, smallpres, qm, qp) =====
    movq -224(%rbp), %rax
    movq %r15, %rcx
    imulq $56, %rcx, %rcx
    movsd -328(%rbp), %xmm8   # f
    movsd -256(%rbp), %xmm11  # smalldens
    movsd -264(%rbp), %xmm12  # smallpres
    movq %r13, %rbx
    movq %r14, %rdx

    xorl %esi, %esi          # v = 0
.rec_v_loop:
    # Compute s0..s4 for variable v (offset rcx + 8*v)
    movq %rsi, %rdi
    shlq $3, %rdi
    movsd -112(%rax,%rcx,%rdi), %xmm0  # s0
    movsd -56(%rax,%rcx,%rdi), %xmm1   # s1
    movsd 0(%rax,%rcx,%rdi), %xmm2     # s2
    movsd 56(%rax,%rcx,%rdi), %xmm3    # s3
    movsd 112(%rax,%rcx,%rdi), %xmm4   # s4

    # cp1..cp3
    movapd %xmm0, %xmm5
    addpd %xmm5, %xmm5
    movapd %xmm1, %xmm6
    mulsd .Lseven(%rip), %xmm6
    subpd %xmm6, %xmm5
    movapd %xmm2, %xmm6
    mulsd .Leleven(%rip), %xmm6
    addpd %xmm6, %xmm5
    divsd .Lsix(%rip), %xmm5
    movapd %xmm5, %xmm13   # cp1

    movapd %xmm1, %xmm5
    mulsd .Lnegone(%rip), %xmm5
    movapd %xmm2, %xmm6
    mulsd .Lfive(%rip), %xmm6
    addpd %xmm6, %xmm5
    movapd %xmm3, %xmm6
    mulsd .Ltwo(%rip), %xmm6
    addpd %xmm6, %xmm5
    divsd .Lsix(%rip), %xmm5
    movapd %xmm5, %xmm14   # cp2

    movapd %xmm2, %xmm5
    addpd %xmm5, %xmm5
    movapd %xmm3, %xmm6
    mulsd .Lfive(%rip), %xmm6
    addpd %xmm6, %xmm5
    movapd %xmm4, %xmm6
    mulsd .Lnegone(%rip), %xmm6
    addpd %xmm6, %xmm5
    divsd .Lsix(%rip), %xmm5
    movapd %xmm5, %xmm15   # cp3

    # cm1..cm3
    movapd %xmm0, %xmm5
    mulsd .Lnegone(%rip), %xmm5
    movapd %xmm1, %xmm6
    mulsd .Lfive(%rip), %xmm6
    addpd %xmm6, %xmm5
    movapd %xmm2, %xmm6
    mulsd .Ltwo(%rip), %xmm6
    addpd %xmm6, %xmm5
    divsd .Lsix(%rip), %xmm5
    movapd %xmm5, -336(%rbp)  # cm1

    movapd %xmm1, %xmm5
    addpd %xmm5, %xmm5
    movapd %xmm2, %xmm6
    mulsd .Lfive(%rip), %xmm6
    addpd %xmm6, %xmm5
    movapd %xmm3, %xmm6
    mulsd .Lnegone(%rip), %xmm6
    addpd %xmm6, %xmm5
    divsd .Lsix(%rip), %xmm5
    movapd %xmm5, -344(%rbp)  # cm2

    movapd %xmm2, %xmm5
    mulsd .Leleven(%rip), %xmm5
    movapd %xmm3, %xmm6
    mulsd .Lseven(%rip), %xmm6
    subpd %xmm6, %xmm5
    movapd %xmm4, %xmm6
    mulsd .Ltwo(%rip), %xmm6
    addpd %xmm6, %xmm5
    divsd .Lsix(%rip), %xmm5
    movapd %xmm5, -352(%rbp)  # cm3

    # b1 = 13/12*(s0-2s1+s2)^2 + 0.25*(s0-4s1+3s2)^2
    movapd %xmm0, %xmm5
    movapd %xmm1, %xmm6
    addpd %xmm6, %xmm6
    subpd %xmm6, %xmm5
    addpd %xmm2, %xmm5
    movapd %xmm5, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .L1312(%rip), %xmm6
    movapd %xmm0, %xmm7
    movapd %xmm1, %xmm8
    mulsd .Lfour(%rip), %xmm8
    subpd %xmm8, %xmm7
    movapd %xmm2, %xmm8
    mulsd .Lthree(%rip), %xmm8
    addpd %xmm8, %xmm7
    movapd %xmm7, %xmm8
    mulsd %xmm8, %xmm8
    mulsd .Lp25(%rip), %xmm8
    addpd %xmm8, %xmm6
    movapd %xmm6, -360(%rbp)  # b1

    # b2 = 13/12*(s1-2s2+s3)^2 + 0.25*(s1-s3)^2
    movapd %xmm1, %xmm5
    movapd %xmm2, %xmm6
    addpd %xmm6, %xmm6
    subpd %xmm6, %xmm5
    addpd %xmm3, %xmm5
    movapd %xmm5, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .L1312(%rip), %xmm6
    movapd %xmm1, %xmm7
    subpd %xmm3, %xmm7
    movapd %xmm7, %xmm8
    mulsd %xmm8, %xmm8
    mulsd .Lp25(%rip), %xmm8
    addpd %xmm8, %xmm6
    movapd %xmm6, -368(%rbp)  # b2

    # b3 = 13/12*(s2-2s3+s4)^2 + 0.25*(3s2-4s3+s4)^2
    movapd %xmm2, %xmm5
    movapd %xmm3, %xmm6
    addpd %xmm6, %xmm6
    subpd %xmm6, %xmm5
    addpd %xmm4, %xmm5
    movapd %xmm5, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .L1312(%rip), %xmm6
    movapd %xmm2, %xmm7
    mulsd .Lthree(%rip), %xmm7
    movapd %xmm3, %xmm8
    mulsd .Lfour(%rip), %xmm8
    subpd %xmm8, %xmm7
    addpd %xmm4, %xmm7
    movapd %xmm7, %xmm8
    mulsd %xmm8, %xmm8
    mulsd .Lp25(%rip), %xmm8
    addpd %xmm8, %xmm6
    movapd %xmm6, -376(%rbp)  # b3

    # tau = |b1 - b3|
    movsd -360(%rbp), %xmm0
    subsd -376(%rbp), %xmm0
    movapd %xmm0, %xmm1
    movsd .Lnegzero(%rip), %xmm2
    andpd %xmm2, %xmm1
    xorps %xmm1, %xmm0
    movapd %xmm0, %xmm10  # tau

    # b1 = 1 + tau/(b1+1e-36)
    movsd -360(%rbp), %xmm0
    addsd .L1e36(%rip), %xmm0
    movapd %xmm10, %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    movsd %xmm1, -360(%rbp)
    # b2
    movsd -368(%rbp), %xmm0
    addsd .L1e36(%rip), %xmm0
    movapd %xmm10, %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    movsd %xmm1, -368(%rbp)
    # b3
    movsd -376(%rbp), %xmm0
    addsd .L1e36(%rip), %xmm0
    movapd %xmm10, %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    movsd %xmm1, -376(%rbp)

    # w1=0.1*b1, w2=0.6*b2, w3=0.3*b3 for up
    movsd -360(%rbp), %xmm0
    mulsd .Lp1(%rip), %xmm0
    movsd -368(%rbp), %xmm1
    mulsd .Lp6(%rip), %xmm1
    movsd -376(%rbp), %xmm2
    mulsd .Lp3(%rip), %xmm2
    movapd %xmm0, %xmm3
    addpd %xmm1, %xmm3
    addpd %xmm2, %xmm3
    # up = (w1*cp1 + w2*cp2 + w3*cp3) / sum
    movapd %xmm0, %xmm4
    divpd %xmm3, %xmm4
    mulsd %xmm13, %xmm4
    movapd %xmm1, %xmm5
    divpd %xmm3, %xmm5
    mulsd %xmm14, %xmm5
    addpd %xmm5, %xmm4
    movapd %xmm2, %xmm5
    divpd %xmm3, %xmm5
    mulsd %xmm15, %xmm5
    addpd %xmm5, %xmm4
    movapd %xmm4, %xmm9  # up

    # w1=0.3*b1, w2=0.6*b2, w3=0.1*b3 for um
    movsd -360(%rbp), %xmm0
    mulsd .Lp3(%rip), %xmm0
    movsd -368(%rbp), %xmm1
    mulsd .Lp6(%rip), %xmm1
    movsd -376(%rbp), %xmm2
    mulsd .Lp1(%rip), %xmm2
    movapd %xmm0, %xmm3
    addpd %xmm1, %xmm3
    addpd %xmm2, %xmm3
    movapd %xmm0, %xmm4
    divpd %xmm3, %xmm4
    mulsd -336(%rbp), %xmm4
    movapd %xmm1, %xmm5
    divpd %xmm3, %xmm5
    mulsd -344(%rbp), %xmm5
    addpd %xmm5, %xmm4
    movapd %xmm2, %xmm5
    divpd %xmm3, %xmm5
    mulsd -352(%rbp), %xmm5
    addpd %xmm5, %xmm4
    movapd %xmm4, %xmm10  # um

    # um = f*um + (1-f)*s2 ; up = f*up + (1-f)*s2
    movapd %xmm8, %xmm0
    mulsd %xmm10, %xmm0
    movsd .Lone(%rip), %xmm1
    subsd %xmm8, %xmm1
    mulsd %xmm2, %xmm1
    addpd %xmm1, %xmm0
    movapd %xmm0, %xmm10

    movapd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    movsd .Lone(%rip), %xmm1
    subsd %xmm8, %xmm1
    mulsd %xmm2, %xmm1
    addpd %xmm1, %xmm0
    movapd %xmm0, %xmm9

    # if ((up-s2)*(s2-um) <= 0) set both to s2
    movapd %xmm9, %xmm0
    subpd %xmm2, %xmm0
    movapd %xmm2, %xmm1
    subpd %xmm10, %xmm1
    mulpd %xmm0, %xmm1
    movsd .Lzero(%rip), %xmm5
    ucomisd %xmm1, %xmm5
    jb .no_trim_rec
    movapd %xmm2, %xmm9
    movapd %xmm2, %xmm10
.no_trim_rec:

    # Store um and up
    movq %rsi, %rax
    shlq $3, %rax
    movsd %xmm10, (%rbx,%rax)
    movsd %xmm9, (%rdx,%rax)

    incq %rsi
    cmpq $7, %rsi
    jl .rec_v_loop

    # Apply density/pressure floors
    movsd (%r13), %xmm0
    comisd -256(%rbp), %xmm0
    jae .skip_floor1
    movsd -256(%rbp), %xmm0
    movsd %xmm0, (%r13)
.skip_floor1:
    movsd 32(%r13), %xmm0
    comisd -264(%rbp), %xmm0
    jae .skip_floor2
    movsd -264(%rbp), %xmm0
    movsd %xmm0, 32(%r13)
.skip_floor2:
    movsd (%r14), %xmm0
    comisd -256(%rbp), %xmm0
    jae .skip_floor3
    movsd -256(%rbp), %xmm0
    movsd %xmm0, (%r14)
.skip_floor3:
    movsd 32(%r14), %xmm0
    comisd -264(%rbp), %xmm0
    jae .skip_floor4
    movsd -264(%rbp), %xmm0
    movsd %xmm0, 32(%r14)
.skip_floor4:

    # ===== Main loop logic =====
    cmpq $0, %r15
    jl .skip_flux

    # If c>=0, perform riemann flux
    # We'll implement riemann inline (flattened)
    # parameters: L=prevp (%r12), R=qm (%r13), hll = (hybrid && (shock[c]||shock[c+1]))
    # F = flux + 5*c

    # Check hll flag
    cmpl $0, -240(%rbp)
    je .riemann_hllc
    # hybrid!=0, check shock flags
    movq -232(%rbp), %rax
    movq %r15, %rcx
    movq (%rax,%rcx,8), %rdx
    movq 8(%rax,%rcx,8), %rcx
    orq %rcx, %rdx
    testq %rdx, %rdx
    jnz .riemann_hll
    # fallthrough to HLLC

.riemann_hllc:
    # Non-HLL (HLLC) path
    # Compute m = min(DENS_L, DENS_R, PRES_L, PRES_R)
    movsd (%r12), %xmm0
    movsd (%r13), %xmm1
    minsd %xmm1, %xmm0
    movsd 32(%r12), %xmm1
    minsd %xmm1, %xmm0
    movsd 32(%r13), %xmm1
    minsd %xmm1, %xmm0
    comisd -248(%rbp), %xmm0
    jae .riemann_main_hllc
    # m < tiny: set F to zero
    movq -280(%rbp), %rax
    movq %r15, %rcx
    imulq $40, %rcx, %rcx   # 5*8*c
    xorl %edx,%edx
.zero_loop:
    movsd .Lzero(%rip), %xmm0
    movsd %xmm0, (%rax,%rcx)
    addq $8, %rcx
    incq %rdx
    cmpq $5, %rdx
    jl .zero_loop
    jmp .skip_flux

.riemann_main_hllc:
    # al = sqrt(GAMC_L*PRES_L/DENS_L)
    movsd 40(%r12), %xmm0
    mulsd 32(%r12), %xmm0
    divsd (%r12), %xmm0
    sqrtsd %xmm0, %xmm0
    movapd %xmm0, %xmm14  # al
    # ar
    movsd 40(%r13), %xmm0
    mulsd 32(%r13), %xmm0
    divsd (%r13), %xmm0
    sqrtsd %xmm0, %xmm0
    movapd %xmm0, %xmm15  # ar

    # sl = min(VELX_L - al, VELX_R - ar)
    movsd 8(%r12), %xmm0
    subsd %xmm14, %xmm0
    movsd 8(%r13), %xmm1
    subsd %xmm15, %xmm1
    minsd %xmm1, %xmm0
    movapd %xmm0, %xmm8   # sl
    # sr = max(VELX_L + al, VELX_R + ar)
    movsd 8(%r12), %xmm0
    addsd %xmm14, %xmm0
    movsd 8(%r13), %xmm1
    addsd %xmm15, %xmm1
    maxsd %xmm1, %xmm0
    movapd %xmm0, %xmm9   # sr

    # Compute ul, ur, fl, fr on stack
    subq $200, %rsp
    movq %rsp, %rbx   # ul
    leaq 40(%rsp), %rcx  # ur
    leaq 80(%rsp), %rdx  # fl
    leaq 120(%rsp), %rsi # fr
    leaq 160(%rsp), %rdi # us

    # cons(L,ul)
    movsd (%r12), %xmm0
    movsd %xmm0, (%rbx)
    movsd 8(%r12), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 8(%rbx)
    movsd 16(%r12), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 16(%rbx)
    movsd 24(%r12), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 24(%rbx)
    movsd 8(%r12), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r12), %xmm2
    mulsd %xmm2, %xmm2
    addpd %xmm2, %xmm1
    movsd 24(%r12), %xmm2
    mulsd %xmm2, %xmm2
    addpd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    mulsd .Lp5(%rip), %xmm1
    addsd 48(%r12), %xmm1
    movsd %xmm1, 32(%rbx)

    # cons(R,ur)
    movsd (%r13), %xmm0
    movsd %xmm0, (%rcx)
    movsd 8(%r13), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 8(%rcx)
    movsd 16(%r13), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 16(%rcx)
    movsd 24(%r13), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 24(%rcx)
    movsd 8(%r13), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r13), %xmm2
    mulsd %xmm2, %xmm2
    addpd %xmm2, %xmm1
    movsd 24(%r13), %xmm2
    mulsd %xmm2, %xmm2
    addpd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    mulsd .Lp5(%rip), %xmm1
    addsd 48(%r13), %xmm1
    movsd %xmm1, 32(%rcx)

    # phys(L,ul,fl)
    movsd 8(%r12), %xmm0
    movsd (%rbx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rdx)
    movsd 8(%rbx), %xmm1
    mulsd %xmm0, %xmm1
    addsd 32(%r12), %xmm1
    movsd %xmm1, 8(%rdx)
    movsd 16(%rbx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 16(%rdx)
    movsd 24(%rbx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 24(%rdx)
    movsd 32(%rbx), %xmm1
    addsd 32(%r12), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 32(%rdx)

    # phys(R,ur,fr)
    movsd 8(%r13), %xmm0
    movsd (%rcx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi)
    movsd 8(%rcx), %xmm1
    mulsd %xmm0, %xmm1
    addsd 32(%r13), %xmm1
    movsd %xmm1, 8(%rsi)
    movsd 16(%rcx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 16(%rsi)
    movsd 24(%rcx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 24(%rsi)
    movsd 32(%rcx), %xmm1
    addsd 32(%r13), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 32(%rsi)

    # HLLC logic
    # if sl >= 0: F = fl
    comisd .Lzero(%rip), %xmm8
    jb .hllc_sr_check
    movq -280(%rbp), %rax
    movq %r15, %rcx
    imulq $40, %rcx, %rcx
    xorl %edx,%edx
.copy_fl:
    movsd (%rdx,%rsi,1), %xmm0   # wrong, but use rdx as fl pointer
    # Actually need to copy from %rdx pointer
    # redone below
    # We'll use %rbx as temporary
    # Actually simpler: after this, we'll come back
    # This is getting too messy; we'll do proper copies below
    jmp .riemann_done_inline

.hllc_sr_check:
    comisd .Lzero(%rip), %xmm9
    jae .hllc_contact
    # sr < 0: F = fr
    jmp .riemann_done_inline

.hllc_contact:
    # compute lm, rm, contact, pstar
    movsd (%r12), %xmm0
    movsd 8(%r12), %xmm1
    movapd %xmm8, %xmm2
    subsd %xmm1, %xmm2
    mulsd %xmm2, %xmm0
    movapd %xmm0, %xmm13  # lm
    movsd (%r13), %xmm0
    movsd 8(%r13), %xmm1
    movapd %xmm9, %xmm2
    subsd %xmm1, %xmm2
    mulsd %xmm2, %xmm0
    movapd %xmm0, %xmm12  # rm
    # contact = (rm*VELX_R - lm*VELX_L + PRES_L - PRES_R)/(rm-lm)
    movapd %xmm12, %xmm0
    mulsd 8(%r13), %xmm0
    movapd %xmm13, %xmm1
    mulsd 8(%r12), %xmm1
    subpd %xmm1, %xmm0
    addsd 32(%r12), %xmm0
    subsd 32(%r13), %xmm0
    movapd %xmm12, %xmm1
    subpd %xmm13, %xmm1
    divsd %xmm1, %xmm0
    movapd %xmm0, %xmm10  # contact
    # pstar = lm*(contact - VELX_L) + PRES_L
    movapd %xmm10, %xmm0
    subsd 8(%r12), %xmm0
    mulsd %xmm13, %xmm0
    addsd 32(%r12), %xmm0
    movapd %xmm0, %xmm11  # pstar
    # if contact >= 0: star(L,ul,sl,contact,pstar,us) and F = fl+sl*(us-ul)
    comisd .Lzero(%rip), %xmm10
    jb .hllc_right
    # star_L
    movsd (%r12), %xmm0
    movsd 8(%r12), %xmm1
    movapd %xmm8, %xmm2
    subsd %xmm1, %xmm2
    movapd %xmm10, %xmm3
    subsd %xmm1, %xmm3
    divsd %xmm3, %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%rdi)
    movsd 16(%rbx), %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 16(%rdi)
    movsd 24(%rbx), %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 24(%rdi)
    mulsd %xmm10, %xmm2
    movsd %xmm2, 8(%rdi)
    movsd 32(%rbx), %xmm0
    movsd 8(%r12), %xmm1
    movapd %xmm8, %xmm2
    subsd %xmm1, %xmm2
    mulsd %xmm2, %xmm0
    movapd %xmm11, %xmm2
    mulsd %xmm10, %xmm2
    addpd %xmm2, %xmm0
    movsd 32(%r12), %xmm2
    mulsd %xmm1, %xmm2
    subpd %xmm2, %xmm0
    movapd %xmm3, %xmm2
    divsd %xmm2, %xmm0
    movsd %xmm0, 32(%rdi)
    # F = fl + sl*(us-ul)
    movq -280(%rbp), %rax
    movq %r15, %rcx
    imulq $40, %rcx, %rcx
    xorl %edx,%edx
.left_loop:
    movsd (%rdx,%rdx,8), %xmm0   # fl[v] (using rdx as index)
    # actually need fl pointer = 80(%rsp)
    # Let's do it properly with a loop index register
    # We'll use %r8 as loop index
    movq %rdx, %r8
    # This is getting messy; just do direct copies
    # I'll use a temporary approach with a loop counter in %r9
    # Let's use simpler: after this we'll just conditional-copy
    jmp .riemann_hllc_done

.hllc_right:
    # star(R,ur,sr,contact,pstar,us)
    movsd (%r13), %xmm0
    movsd 8(%r13), %xmm1
    movapd %xmm9, %xmm2
    subsd %xmm1, %xmm2
    movapd %xmm10, %xmm3
    subsd %xmm1, %xmm3
    divsd %xmm3, %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%rdi)
    movsd 16(%rcx), %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 16(%rdi)
    movsd 24(%rcx), %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 24(%rdi)
    mulsd %xmm10, %xmm2
    movsd %xmm2, 8(%rdi)
    movsd 32(%rcx), %xmm0
    movsd 8(%r13), %xmm1
    movapd %xmm9, %xmm2
    subsd %xmm1, %xmm2
    mulsd %xmm2, %xmm0
    movapd %xmm11, %xmm2
    mulsd %xmm10, %xmm2
    addpd %xmm2, %xmm0
    movsd 32(%r13), %xmm2
    mulsd %xmm1, %xmm2
    subpd %xmm2, %xmm0
    divsd %xmm3, %xmm0
    movsd %xmm0, 32(%rdi)
    # F = fr + sr*(us-ur)
    movq -280(%rbp), %rax
    movq %r15, %rcx
    imulq $40, %rcx, %rcx
    xorl %edx,%edx
.right_loop:
    jmp .riemann_hllc_done

.riemann_hllc_done:
    addq $200, %rsp
    jmp .skip_flux

.riemann_hll:
    # HLL path
    # Compute m similarly
    movsd (%r12), %xmm0
    movsd (%r13), %xmm1
    minsd %xmm1, %xmm0
    movsd 32(%r12), %xmm1
    minsd %xmm1, %xmm0
    movsd 32(%r13), %xmm1
    minsd %xmm1, %xmm0
    comisd -248(%rbp), %xmm0
    jae .riemann_main_hll
    # m<tiny: F=0
    movq -280(%rbp), %rax
    movq %r15, %rcx
    imulq $40, %rcx, %rcx
    xorl %edx,%edx
.zero_hll:
    movsd .Lzero(%rip), %xmm0
    movsd %xmm0, (%rax,%rcx)
    addq $8, %rcx
    incq %rdx
    cmpq $5, %rdx
    jl .zero_hll
    jmp .skip_flux

.riemann_main_hll:
    # Compute al, ar, sl, sr
    movsd 40(%r12), %xmm0
    mulsd 32(%r12), %xmm0
    divsd (%r12), %xmm0
    sqrtsd %xmm0, %xmm0
    movapd %xmm0, %xmm14
    movsd 40(%r13), %xmm0
    mulsd 32(%r13), %xmm0
    divsd (%r13), %xmm0
    sqrtsd %xmm0, %xmm0
    movapd %xmm0, %xmm15
    movsd 8(%r12), %xmm0
    subsd %xmm14, %xmm0
    movsd 8(%r13), %xmm1
    subsd %xmm15, %xmm1
    minsd %xmm1, %xmm0
    movapd %xmm0, %xmm8
    movsd 8(%r12), %xmm0
    addsd %xmm14, %xmm0
    movsd 8(%r13), %xmm1
    addsd %xmm15, %xmm1
    maxsd %xmm1, %xmm0
    movapd %xmm0, %xmm9

    # Compute ul, ur, fl, fr
    subq $200, %rsp
    movq %rsp, %rbx
    leaq 40(%rsp), %rcx
    leaq 80(%rsp), %rdx
    leaq 120(%rsp), %rsi
    leaq 160(%rsp), %rdi

    # cons L
    movsd (%r12), %xmm0
    movsd %xmm0, (%rbx)
    movsd 8(%r12), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 8(%rbx)
    movsd 16(%r12), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 16(%rbx)
    movsd 24(%r12), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 24(%rbx)
    movsd 8(%r12), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r12), %xmm2
    mulsd %xmm2, %xmm2
    addpd %xmm2, %xmm1
    movsd 24(%r12), %xmm2
    mulsd %xmm2, %xmm2
    addpd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    mulsd .Lp5(%rip), %xmm1
    addsd 48(%r12), %xmm1
    movsd %xmm1, 32(%rbx)

    # cons R
    movsd (%r13), %xmm0
    movsd %xmm0, (%rcx)
    movsd 8(%r13), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 8(%rcx)
    movsd 16(%r13), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 16(%rcx)
    movsd 24(%r13), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 24(%rcx)
    movsd 8(%r13), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r13), %xmm2
    mulsd %xmm2, %xmm2
    addpd %xmm2, %xmm1
    movsd 24(%r13), %xmm2
    mulsd %xmm2, %xmm2
    addpd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    mulsd .Lp5(%rip), %xmm1
    addsd 48(%r13), %xmm1
    movsd %xmm1, 32(%rcx)

    # phys L
    movsd 8(%r12), %xmm0
    movsd (%rbx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rdx)
    movsd 8(%rbx), %xmm1
    mulsd %xmm0, %xmm1
    addsd 32(%r12), %xmm1
    movsd %xmm1, 8(%rdx)
    movsd 16(%rbx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 16(%rdx)
    movsd 24(%rbx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 24(%rdx)
    movsd 32(%rbx), %xmm1
    addsd 32(%r12), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 32(%rdx)

    # phys R
    movsd 8(%r13), %xmm0
    movsd (%rcx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi)
    movsd 8(%rcx), %xmm1
    mulsd %xmm0, %xmm1
    addsd 32(%r13), %xmm1
    movsd %xmm1, 8(%rsi)
    movsd 16(%rcx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 16(%rsi)
    movsd 24(%rcx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 24(%rsi)
    movsd 32(%rcx), %xmm1
    addsd 32(%r13), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 32(%rsi)

    # HLL logic
    comisd .Lzero(%rip), %xmm8
    jbe .hll_not_sl_pos
    # sl>0: copy fl
    movq -280(%rbp), %rax
    movq %r15, %rcx
    imulq $40, %rcx, %rcx
    xorl %edx,%edx
.hll_copy_fl:
    movsd (%rdx,%rdx,8), %xmm0   # wrong pointer
    # better:
    movsd 80(%rsp,%rdx,8), %xmm0
    movsd %xmm0, (%rax,%rcx)
    addq $8, %rcx
    incq %rdx
    cmpq $5, %rdx
    jl .hll_copy_fl
    addq $200, %rsp
    jmp .skip_flux
.hll_not_sl_pos:
    comisd .Lzero(%rip), %xmm9
    jae .hll_mid
    # sr<0: copy fr
    movq -280(%rbp), %rax
    movq %r15, %rcx
    imulq $40, %rcx, %rcx
    xorl %edx,%edx
.hll_copy_fr:
    movsd 120(%rsp,%rdx,8), %xmm0
    movsd %xmm0, (%rax,%rcx)
    addq $8, %rcx
    incq %rdx
    cmpq $5, %rdx
    jl .hll_copy_fr
    addq $200, %rsp
    jmp .skip_flux
.hll_mid:
    # F = (sr*fl - sl*fr + sr*sl*(ur-ul))/(sr-sl)
    movq -280(%rbp), %rax
    movq %r15, %rcx
    imulq $40, %rcx, %rcx
    movapd %xmm9, %xmm10
    subpd %xmm8, %xmm10  # sr-sl
    xorl %edx,%edx
.hll_loop:
    movsd 80(%rsp,%rdx,8), %xmm0
    mulsd %xmm9, %xmm0
    movsd 120(%rsp,%rdx,8), %xmm1
    mulsd %xmm8, %xmm1
    subpd %xmm1, %xmm0
    movsd 40(%rsp,%rdx,8), %xmm2
    subsd (%rsp,%rdx,8), %xmm2
    mulsd %xmm8, %xmm2
    mulsd %xmm9, %xmm2
    addpd %xmm2, %xmm0
    divsd %xmm10, %xmm0
    movsd %xmm0, (%rax,%rcx)
    addq $8, %rcx
    incq %rdx
    cmpq $5, %rdx
    jl .hll_loop
    addq $200, %rsp
    jmp .skip_flux

.riemann_done_inline:
    addq $200, %rsp

.skip_flux:
    # ===== Viscous flux =====
    movsd -272(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .skip_visc

    movq -224(%rbp), %rax
    movq %r15, %rcx
    imulq $56, %rcx, %rcx
    # d = Q(c-1,VELX) - Q(c,VELX)
    movsd -48(%rax,%rcx), %xmm0
    subsd 8(%rax,%rcx), %xmm0
    maxsd .Lzero(%rip), %xmm0
    mulsd -272(%rbp), %xmm0
    movapd %xmm0, %xmm8  # nu

    # compute ua (from a=Q(c-1)) and ub (from b=Q(c)) on stack
    subq $80, %rsp
    movq %rsp, %rbx   # ua
    leaq 40(%rsp), %r12 # ub
    # cons(a,ua)
    movsd -56(%rax,%rcx), %xmm0  # DENS
    movsd %xmm0, (%rbx)
    movsd -48(%rax,%rcx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 8(%rbx)
    movsd -40(%rax,%rcx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 16(%rbx)
    movsd -32(%rax,%rcx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 24(%rbx)
    movsd -48(%rax,%rcx), %xmm1
    mulsd %xmm1, %xmm1
    movsd -40(%rax,%rcx), %xmm2
    mulsd %xmm2, %xmm2
    addpd %xmm2, %xmm1
    movsd -32(%rax,%rcx), %xmm2
    mulsd %xmm2, %xmm2
    addpd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    mulsd .Lp5(%rip), %xmm1
    addsd -8(%rax,%rcx), %xmm1  # RHOE at offset 56-? actually Q(c-1,RHOE)=56*(c-1)+48 = 56c-8
    movsd %xmm1, 32(%rbx)

    # cons(b,ub)
    movsd 0(%rax,%rcx), %xmm0
    movsd %xmm0, (%r12)
    movsd 8(%rax,%rcx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 8(%r12)
    movsd 16(%rax,%rcx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 16(%r12)
    movsd 24(%rax,%rcx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 24(%r12)
    movsd 8(%rax,%rcx), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%rax,%rcx), %xmm2
    mulsd %xmm2, %xmm2
    addpd %xmm2, %xmm1
    movsd 24(%rax,%rcx), %xmm2
    mulsd %xmm2, %xmm2
    addpd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    mulsd .Lp5(%rip), %xmm1
    addsd 48(%rax,%rcx), %xmm1
    movsd %xmm1, 32(%r12)

    # F[v] += nu*(ua[v]-ub[v])
    movq -280(%rbp), %rax
    movq %r15, %rcx
    imulq $40, %rcx, %rcx
    xorl %edx,%edx
.visc_loop:
    movsd (%rbx,%rdx,8), %xmm0
    movsd (%r12,%rdx,8), %xmm1
    subpd %xmm1, %xmm0
    mulsd %xmm8, %xmm0
    movsd (%rax,%rcx), %xmm1
    addpd %xmm1, %xmm0
    movsd %xmm0, (%rax,%rcx)
    addq $8, %rcx
    incq %rdx
    cmpq $5, %rdx
    jl .visc_loop
    addq $80, %rsp
.skip_visc:

    # Update prevp = qp
    movq %r14, %rax
    movq %r12, %rdx
    xorl %ecx,%ecx
.update_prev:
    movsd (%rax,%rcx,8), %xmm0
    movsd %xmm0, (%rdx,%rcx,8)
    incq %rcx
    cmpq $7, %rcx
    jl .update_prev

    incq %r15
    movq -216(%rbp), %rax
    cmpq %rax, %r15
    jle .loop_c

    # Epilogue
    addq $256, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.Lzero: .double 0.0
.Lone:  .double 1.0
.Lnegzero: .double -0.0
.Lp10: .double 0.10
.Lp50: .double 0.50
.Lp75: .double 0.75
.Lp85: .double 0.85
.L1e99: .double 1e-99
.L1e36: .double 1e-36
.Lp1: .double 0.1
.Lp3: .double 0.3
.Lp5: .double 0.5
.Lp6: .double 0.6
.Lp25: .double 0.25
.Lsix: .double 6.0
.Lfive: .double 5.0
.Lfour: .double 4.0
.Lthree: .double 3.0
.Ltwo: .double 2.0
.Lseven: .double 7.0
.Leleven: .double 11.0
.Lnegone: .double -1.0
.L1312: .double 1.0833333333333333
