    .text
    .globl ni_faceflux
    .type ni_faceflux, @function

ni_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $600, %rsp

    # Save arguments
    movq %rdi, -584(%rbp)   # n
    movq %rsi, -592(%rbp)   # q
    movq %rdx, -600(%rbp)   # shock
    movl %ecx, -604(%rbp)   # hybrid
    movsd %xmm0, -616(%rbp) # tiny
    movsd %xmm1, -624(%rbp) # smalldens
    movsd %xmm2, -632(%rbp) # smallpres
    movsd %xmm3, -640(%rbp) # cvisc
    movq %r8, -648(%rbp)    # flux

    # Local arrays (7 doubles each)
    # prevp at -56(%rbp)
    # qm   at -112(%rbp)
    # qp   at -168(%rbp)
    leaq -56(%rbp), %r12
    leaq -112(%rbp), %r13
    leaq -168(%rbp), %r14

    # Initialize c = -1
    movq $-1, %r15

.Lloop_c:

    # ===== flattening(q, c) =====
    movq -592(%rbp), %rax
    movq %r15, %rcx
    imulq $56, %rcx, %rcx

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
    jae .Lflatten_done
    # fz = clamp((0.75 - z)/0.50, 0, 1)
    movsd .Lp75(%rip), %xmm0
    subsd -312(%rbp), %xmm0
    divsd .Lp50(%rip), %xmm0
    minsd .Lone(%rip), %xmm0
    maxsd .Lzero(%rip), %xmm0
    # f = max(a, fz)
    maxsd -320(%rbp), %xmm0
    movsd %xmm0, -328(%rbp)
.Lflatten_done:
    # f = min(f, 1)
    movsd -328(%rbp), %xmm0
    minsd .Lone(%rip), %xmm0
    movsd %xmm0, -328(%rbp)

    # ===== reconstruct(q, c, f, smalldens, smallpres, qm, qp) =====
    movq -592(%rbp), %rax
    movq %r15, %rcx
    imulq $56, %rcx, %rcx
    movsd -328(%rbp), %xmm8   # f
    movsd -624(%rbp), %xmm11  # smalldens
    movsd -632(%rbp), %xmm12  # smallpres
    movq %r13, %rbx
    movq %r14, %rdx

    xorl %esi, %esi          # v = 0
.Lrec_v_loop:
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
    jb .Lno_trim_rec
    movapd %xmm2, %xmm9
    movapd %xmm2, %xmm10
.Lno_trim_rec:

    # Store um and up
    movq %rsi, %rax
    shlq $3, %rax
    movsd %xmm10, (%rbx,%rax)
    movsd %xmm9, (%rdx,%rax)

    incq %rsi
    cmpq $7, %rsi
    jl .Lrec_v_loop

    # Apply density/pressure floors
    movsd (%r13), %xmm0
    comisd -624(%rbp), %xmm0
    jae .Lskip_floor1
    movsd -624(%rbp), %xmm0
    movsd %xmm0, (%r13)
.Lskip_floor1:
    movsd 32(%r13), %xmm0
    comisd -632(%rbp), %xmm0
    jae .Lskip_floor2
    movsd -632(%rbp), %xmm0
    movsd %xmm0, 32(%r13)
.Lskip_floor2:
    movsd (%r14), %xmm0
    comisd -624(%rbp), %xmm0
    jae .Lskip_floor3
    movsd -624(%rbp), %xmm0
    movsd %xmm0, (%r14)
.Lskip_floor3:
    movsd 32(%r14), %xmm0
    comisd -632(%rbp), %xmm0
    jae .Lskip_floor4
    movsd -632(%rbp), %xmm0
    movsd %xmm0, 32(%r14)
.Lskip_floor4:

    # ===== Main loop logic =====
    cmpq $0, %r15
    jl .Lskip_flux

    # If c>=0, perform riemann flux
    # Check hll flag
    movq -604(%rbp), %rax
    testq %rax, %rax
    je .Lriemann_hllc

    # hybrid!=0, check shock flags
    movq -600(%rbp), %rax
    movq %r15, %rcx
    movq (%rax,%rcx,8), %rdx
    movq 8(%rax,%rcx,8), %rcx
    orq %rcx, %rdx
    testq %rdx, %rdx
    jnz .Lriemann_hll

.Lriemann_hllc:
    # Non-HLL (HLLC) path
    # Compute m = min(DENS_L, DENS_R, PRES_L, PRES_R)
    movsd (%r12), %xmm0
    movsd (%r13), %xmm1
    minsd %xmm1, %xmm0
    movsd 32(%r12), %xmm1
    minsd %xmm1, %xmm0
    movsd 32(%r13), %xmm1
    minsd %xmm1, %xmm0
    comisd -616(%rbp), %xmm0
    jae .Lriemann_main_hllc
    # m < tiny: set F to zero
    movq -648(%rbp), %rax
    movq %r15, %rcx
    imulq $40, %rcx, %rcx
    xorl %edx,%edx
.Lzero_loop:
    movsd .Lzero(%rip), %xmm0
    movsd %xmm0, (%rax,%rcx)
    addq $8, %rcx
    incq %rdx
    cmpq $5, %rdx
    jl .Lzero_loop
    jmp .Lskip_flux

.Lriemann_main_hllc:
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
    comisd .Lzero(%rip), %xmm8
    jb .Lhllc_sr_check
    # sl >= 0: F = fl
    movq -648(%rbp), %rax
    movq %r15, %rcx
    imulq $40, %rcx, %rcx
    xorl %edx,%edx
.Lcopy_fl_hllc:
    movsd 80(%rsp,%rdx,8), %xmm0
    movsd %xmm0, (%rax,%rcx)
    addq $8, %rcx
    incq %rdx
    cmpq $5, %rdx
    jl .Lcopy_fl_hllc
    addq $200, %rsp
    jmp .Lskip_flux

.Lhllc_sr_check:
    comisd .Lzero(%rip), %xmm9
    jae .Lhllc_contact
    # sr < 0: F = fr
    movq -648(%rbp), %rax
    movq %r15, %rcx
    imulq $40, %rcx, %rcx
    xorl %edx,%edx
.Lcopy_fr_hllc:
    movsd 120(%rsp,%rdx,8), %xmm0
    movsd %xmm0, (%rax,%rcx)
    addq $8, %rcx
    incq %rdx
    cmpq $5, %rdx
    jl .Lcopy_fr_hllc
    addq $200, %rsp
    jmp .Lskip_flux

.Lhllc_contact:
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
    jb .Lhllc_right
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
    movq -648(%rbp), %rax
    movq %r15, %rcx
    imulq $40, %rcx, %rcx
    xorl %edx,%edx
.Lhllc_left_loop:
    movsd 80(%rsp,%rdx,8), %xmm0
    movapd %xmm8, %xmm1
    mulsd %xmm1, %xmm0
    movapd %xmm8, %xmm1
    mulsd (%rbx,%rdx,8), %xmm1
    subpd %xmm1, %xmm0
    movapd %xmm1, %xmm2
    mulsd %xmm8, %xmm2
    addpd %xmm2, %xmm0
    # wait, this is wrong. Let's do it properly:
    # F = fl + sl*(us-ul)
    movapd %xmm8, %xmm1
    mulsd (%rdi,%rdx,8), %xmm1
    movapd %xmm8, %xmm2
    mulsd (%rbx,%rdx,8), %xmm2
    subpd %xmm2, %xmm1
    movapd 80(%rsp,%rdx,8), %xmm0
    addpd %xmm1, %xmm0
    movsd %xmm0, (%rax,%rcx)
    addq $8, %rcx
    incq %rdx
    cmpq $5, %rdx
    jl .Lhllc_left_loop
    addq $200, %rsp
    jmp .Lskip_flux

.Lhllc_right:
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
    movq -648(%rbp), %rax
    movq %r15, %rcx
    imulq $40, %rcx, %rcx
    xorl %edx,%edx
.Lhllc_right_loop:
    movapd %xmm9, %xmm1
    mulsd (%rdi,%rdx,8), %xmm1
    movapd %xmm9, %xmm2
    mulsd (%rcx,%rdx,8), %xmm2
    subpd %xmm2, %xmm1
    movapd 120(%rsp,%rdx,8), %xmm0
    addpd %xmm1, %xmm0
    movsd %xmm0, (%rax,%rcx)
    addq $8, %rcx
    incq %rdx
    cmpq $5, %rdx
    jl .Lhllc_right_loop
    addq $200, %rsp
    jmp .Lskip_flux

.Lriemann_hll:
    # HLL path
    # Compute m similarly
    movsd (%r12), %xmm0
    movsd (%r13), %xmm1
    minsd %xmm1, %xmm0
    movsd 32(%r12), %xmm1
    minsd %xmm1, %xmm0
    movsd 32(%r13), %xmm1
    minsd %xmm1, %xmm0
    comisd -616(%rbp), %xmm0
    jae .Lriemann_main_hll
    # m<tiny: F=0
    movq -648(%rbp), %rax
    movq %r15, %rcx
    imulq $40, %rcx, %rcx
    xorl %edx,%edx
.Lzero_hll:
    movsd .Lzero(%rip), %xmm0
    movsd %xmm0, (%rax,%rcx)
    addq $8, %rcx
    incq %rdx
    cmpq $5, %rdx
    jl .Lzero_hll
    jmp .Lskip_flux

.Lriemann_main_hll:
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
    jbe .Lhll_not_sl_pos
    # sl>0: copy fl
    movq -648(%rbp), %rax
    movq %r15, %rcx
    imulq $40, %rcx, %rcx
    xorl %edx,%edx
.Lhll_copy_fl:
    movsd 80(%rsp,%rdx,8), %xmm0
    movsd %xmm0, (%rax,%rcx)
    addq $8, %rcx
    incq %rdx
    cmpq $5, %rdx
    jl .Lhll_copy_fl
    addq $200, %rsp
    jmp .Lskip_flux
.Lhll_not_sl_pos:
    comisd .Lzero(%rip), %xmm9
    jae .Lhll_mid
    # sr<0: copy fr
    movq -648(%rbp), %rax
    movq %r15, %rcx
    imulq $40, %rcx, %rcx
    xorl %edx,%edx
.Lhll_copy_fr:
    movsd 120(%rsp,%rdx,8), %xmm0
    movsd %xmm0, (%rax,%rcx)
    addq $8, %rcx
    incq %rdx
    cmpq $5, %rdx
    jl .Lhll_copy_fr
    addq $200, %rsp
    jmp .Lskip_flux
.Lhll_mid:
    # F = (sr*fl - sl*fr + sr*sl*(ur-ul))/(sr-sl)
    movq -648(%rbp), %rax
    movq %r15, %rcx
    imulq $40, %rcx, %rcx
    movapd %xmm9, %xmm10
    subpd %xmm8, %xmm10  # sr-sl
    xorl %edx,%edx
.Lhll_loop:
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
    jl .Lhll_loop
    addq $200, %rsp

.Lskip_flux:

    # ===== Viscous flux =====
    movsd -640(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .Lskip_visc

    movq -592(%rbp), %rax
    movq %r15, %rcx
    imulq $56, %rcx, %rcx
    # d = Q(c-1,VELX) - Q(c,VELX)
    movsd -48(%rax,%rcx), %xmm0
    subsd 8(%rax,%rcx), %xmm0
    maxsd .Lzero(%rip), %xmm0
    mulsd -640(%rbp), %xmm0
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
    addsd -8(%rax,%rcx), %xmm1  # RHOE at offset 56-8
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
    movq -648(%rbp), %rax
    movq %r15, %rcx
    imulq $40, %rcx, %rcx
    xorl %edx,%edx
.Lvisc_loop:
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
    jl .Lvisc_loop
    addq $80, %rsp
.Lskip_visc:

    # Update prevp = qp
    movq %r14, %rax
    movq %r12, %rdx
    xorl %ecx,%ecx
.Lupdate_prev:
    movsd (%rax,%rcx,8), %xmm0
    movsd %xmm0, (%rdx,%rcx,8)
    incq %rcx
    cmpq $7, %rcx
    jl .Lupdate_prev

    incq %r15
    movq -584(%rbp), %rax
    cmpq %rax, %r15
    jle .Lloop_c

    # Epilogue
    addq $600, %rsp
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

    .size ni_faceflux, .-ni_faceflux
    .section .note.GNU-stack,"",@progbits
