.text
.globl ni_faceflux
ni_faceflux:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $528, %rsp          # large frame for temps

    # Save arguments
    movq %rdi, -8(%rbp)       # n
    movq %rsi, -16(%rbp)      # q
    movq %rdx, -24(%rbp)      # shock
    movq %rcx, -32(%rbp)      # hybrid
    movsd %xmm0, -40(%rbp)    # tiny
    movsd %xmm1, -48(%rbp)    # smalldens
    movsd %xmm2, -56(%rbp)    # smallpres
    movsd %xmm3, -64(%rbp)    # cvisc
    movq 16(%rbp), %rax       # flux (9th arg on stack)
    movq %rax, -72(%rbp)

    # Allocate arrays on stack
    # coef: (n+2) doubles
    movq -8(%rbp), %rax
    addq $2, %rax
    imulq $8, %rax
    addq $15, %rax
    andq $-16, %rax
    subq %rax, %rsp
    movq %rsp, -80(%rbp)      # coef

    # left/right arrays: each (n+2)*7 doubles
    movq -8(%rbp), %rax
    addq $2, %rax
    imulq $7, %rax
    imulq $8, %rax
    addq $15, %rax
    andq $-16, %rax
    subq %rax, %rsp
    movq %rsp, -88(%rbp)      # left base

    # right base = left + offset (7*(n+2)*8)
    movq -8(%rbp), %rax
    addq $2, %rax
    imulq $7, %rax
    imulq $8, %rax
    addq %rax, %rsp
    movq %rsp, -96(%rbp)      # right base

    # ===== STEP 1: Flattening =====
    movq $-1, %rdi            # c from -1 to n
.Lflatten_loop:
    # load p(c-2), p(c-1), p(c), p(c+1), p(c+2)
    movq -16(%rbp), %rax      # q base
    # p(c-2)
    leaq -2(%rdi), %rcx
    imulq $7, %rcx
    addq $21, %rcx
    movsd (%rax,%rcx,8), %xmm0
    # p(c-1)
    leaq -1(%rdi), %rcx
    imulq $7, %rcx
    addq $21, %rcx
    movsd (%rax,%rcx,8), %xmm1
    # p(c)
    movq %rdi, %rcx
    imulq $7, %rcx
    addq $21, %rcx
    movsd (%rax,%rcx,8), %xmm2
    movsd 40(%rax,%rcx,8), %xmm7   # gamma(c)
    # p(c+1)
    leaq 1(%rdi), %rcx
    imulq $7, %rcx
    addq $21, %rcx
    movsd (%rax,%rcx,8), %xmm3
    # p(c+2)
    leaq 2(%rdi), %rcx
    imulq $7, %rcx
    addq $21, %rcx
    movsd (%rax,%rcx,8), %xmm4

    # d = |p(c+1) - p(c-1)|
    movsd %xmm3, %xmm5
    subsd %xmm1, %xmm5
    andpd .Labsmask(%rip), %xmm5

    # denom = max(|p(c+2)-p(c-2)|, 1e-99)
    movsd %xmm4, %xmm6
    subsd %xmm0, %xmm6
    andpd .Labsmask(%rip), %xmm6
    maxsd .Lsmall(%rip), %xmm6

    # b = d/denom
    movsd %xmm5, %xmm0
    divsd %xmm6, %xmm0
    movsd %xmm0, -104(%rbp)

    # z = b / (gamma(c) * p(c))
    movsd %xmm7, %xmm1
    mulsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -112(%rbp)

    # u(c+1) and u(c)
    # u(c+1)
    leaq 1(%rdi), %rcx
    imulq $7, %rcx
    addq $21+1, %rcx         # offset for var 1
    movq -16(%rbp), %rax
    movsd (%rax,%rcx,8), %xmm0
    # u(c)
    movq %rdi, %rcx
    imulq $7, %rcx
    addq $21+1, %rcx
    movsd (%rax,%rcx,8), %xmm1

    ucomisd %xmm1, %xmm0
    jae .Lflatten_one

    # coefficient = max( (0.85-b)/0.10, (0.75-z)/0.50 ) clamped 0..1
    movsd .Lc85(%rip), %xmm2
    subsd -104(%rbp), %xmm2
    divsd .Lc10(%rip), %xmm2

    movsd .Lc75(%rip), %xmm3
    subsd -112(%rbp), %xmm3
    divsd .Lc50(%rip), %xmm3

    maxsd %xmm3, %xmm2
    maxsd .Lzerod(%rip), %xmm2
    minsd .Lone(%rip), %xmm2
    jmp .Lflatten_store

.Lflatten_one:
    movsd .Lone(%rip), %xmm2

.Lflatten_store:
    # coef[c+1] = %xmm2
    movq -80(%rbp), %rax
    leaq 1(%rdi), %rcx
    movsd %xmm2, (%rax,%rcx,8)

    incq %rdi
    movq -8(%rbp), %rax
    cmpq %rax, %rdi
    jle .Lflatten_loop

    # ===== STEP 2: Reconstruction =====
    movq $-1, %rdi            # cell index
.Lrecon_cell_loop:
    xorl %esi, %esi           # variable index
.Lrecon_var_loop:
    # Load s0..s4
    movq -16(%rbp), %rax
    # s0 = q[(c-2)*7 + 3 + var]
    leaq -2(%rdi), %rcx
    imulq $7, %rcx
    addq $21, %rcx
    addq %rsi, %rcx
    movsd (%rax,%rcx,8), %xmm0
    # s1
    leaq -1(%rdi), %rcx
    imulq $7, %rcx
    addq $21, %rcx
    addq %rsi, %rcx
    movsd (%rax,%rcx,8), %xmm1
    # s2
    movq %rdi, %rcx
    imulq $7, %rcx
    addq $21, %rcx
    addq %rsi, %rcx
    movsd (%rax,%rcx,8), %xmm2
    # s3
    leaq 1(%rdi), %rcx
    imulq $7, %rcx
    addq $21, %rcx
    addq %rsi, %rcx
    movsd (%rax,%rcx,8), %xmm3
    # s4
    leaq 2(%rdi), %rcx
    imulq $7, %rcx
    addq $21, %rcx
    addq %rsi, %rcx
    movsd (%rax,%rcx,8), %xmm4

    # ----- b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    addsd %xmm6, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    mulsd .Lc13(%rip), %xmm5

    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    addsd %xmm7, %xmm7
    addsd %xmm7, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    addsd %xmm7, %xmm7
    addsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .Lc14(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -120(%rbp)   # b1

    # ----- b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2
    movsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    addsd %xmm6, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    mulsd .Lc13(%rip), %xmm5

    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .Lc14(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -128(%rbp)   # b2

    # ----- b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2
    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    addsd %xmm6, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    mulsd .Lc13(%rip), %xmm5

    movsd %xmm2, %xmm6
    addsd %xmm6, %xmm6
    addsd %xmm6, %xmm6
    movsd %xmm3, %xmm7
    addsd %xmm7, %xmm7
    addsd %xmm7, %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .Lc14(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -136(%rbp)   # b3

    # tau = |b1-b3|
    movsd -120(%rbp), %xmm0
    subsd -136(%rbp), %xmm0
    andpd .Labsmask(%rip), %xmm0
    movsd %xmm0, -144(%rbp)   # tau

    # c1 = 1 + tau/(b1+1e-36)
    movsd -120(%rbp), %xmm0
    addsd .Leps(%rip), %xmm0
    movsd -144(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    movsd %xmm1, -152(%rbp)   # c1

    movsd -128(%rbp), %xmm0
    addsd .Leps(%rip), %xmm0
    movsd -144(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    movsd %xmm1, -160(%rbp)   # c2

    movsd -136(%rbp), %xmm0
    addsd .Leps(%rip), %xmm0
    movsd -144(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    movsd %xmm1, -168(%rbp)   # c3

    # right weights
    movsd .Lc1(%rip), %xmm7
    mulsd -152(%rbp), %xmm7   # 0.1*c1
    movsd .Lc6(%rip), %xmm8
    mulsd -160(%rbp), %xmm8   # 0.6*c2
    movsd .Lc3(%rip), %xmm9
    mulsd -168(%rbp), %xmm9   # 0.3*c3
    movsd %xmm7, %xmm10
    addsd %xmm8, %xmm10
    addsd %xmm9, %xmm10
    divsd %xmm10, %xmm7
    divsd %xmm10, %xmm8
    divsd %xmm10, %xmm9

    # right = (2s0-7s1+11s2)/6 * w1r + (-s1+5s2+2s3)/6 * w2r + (2s2+5s3-s4)/6 * w3r
    movsd %xmm0, %xmm10
    addsd %xmm10, %xmm10        # 2s0
    movsd %xmm1, %xmm11
    mulsd .L7(%rip), %xmm11
    subsd %xmm11, %xmm10
    movsd %xmm2, %xmm11
    mulsd .L11(%rip), %xmm11
    addsd %xmm11, %xmm10
    divsd .L6(%rip), %xmm10
    mulsd %xmm7, %xmm10

    movsd %xmm1, %xmm11
    xorps %xmm13, %xmm13
    subsd %xmm11, %xmm13       # -s1
    movsd %xmm2, %xmm11
    mulsd .L5(%rip), %xmm11
    addsd %xmm11, %xmm13
    movsd %xmm3, %xmm11
    addsd %xmm11, %xmm11
    addsd %xmm11, %xmm13
    divsd .L6(%rip), %xmm13
    mulsd %xmm8, %xmm13
    addsd %xmm13, %xmm10

    movsd %xmm2, %xmm11
    addsd %xmm11, %xmm11       # 2s2
    movsd %xmm3, %xmm13
    mulsd .L5(%rip), %xmm13
    addsd %xmm13, %xmm11
    movsd %xmm4, %xmm13
    subsd %xmm13, %xmm11       # -s4
    divsd .L6(%rip), %xmm11
    mulsd %xmm9, %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm10, -176(%rbp)   # right

    # left weights
    movsd .Lc3(%rip), %xmm7
    mulsd -152(%rbp), %xmm7
    movsd .Lc6(%rip), %xmm8
    mulsd -160(%rbp), %xmm8
    movsd .Lc1(%rip), %xmm9
    mulsd -168(%rbp), %xmm9
    movsd %xmm7, %xmm10
    addsd %xmm8, %xmm10
    addsd %xmm9, %xmm10
    divsd %xmm10, %xmm7
    divsd %xmm10, %xmm8
    divsd %xmm10, %xmm9

    # left = (-s0+5s1+2s2)/6 * w1l + (2s1+5s2-s3)/6 * w2l + (11s2-7s3+2s4)/6 * w3l
    movsd %xmm0, %xmm10
    xorps %xmm11, %xmm11
    subsd %xmm10, %xmm11       # -s0
    movsd %xmm1, %xmm10
    mulsd .L5(%rip), %xmm10
    addsd %xmm10, %xmm11
    movsd %xmm2, %xmm10
    addsd %xmm10, %xmm10
    addsd %xmm10, %xmm11
    divsd .L6(%rip), %xmm11
    mulsd %xmm7, %xmm11

    movsd %xmm1, %xmm10
    addsd %xmm10, %xmm10       # 2s1
    movsd %xmm2, %xmm13
    mulsd .L5(%rip), %xmm13
    addsd %xmm13, %xmm10
    movsd %xmm3, %xmm13
    subsd %xmm13, %xmm10
    divsd .L6(%rip), %xmm10
    mulsd %xmm8, %xmm10
    addsd %xmm10, %xmm11

    movsd %xmm2, %xmm10
    mulsd .L11(%rip), %xmm10
    movsd %xmm3, %xmm13
    mulsd .L7(%rip), %xmm13
    subsd %xmm13, %xmm10
    movsd %xmm4, %xmm13
    addsd %xmm13, %xmm13
    addsd %xmm13, %xmm10
    divsd .L6(%rip), %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm10, %xmm11
    movsd %xmm11, -184(%rbp)   # left

    # Mix with cell value
    movq -80(%rbp), %rax
    leaq 1(%rdi), %rcx
    movsd (%rax,%rcx,8), %xmm14 # coef

    # right = coef*right + (1-coef)*s2
    movsd -176(%rbp), %xmm10
    mulsd %xmm14, %xmm10
    movsd .Lone(%rip), %xmm11
    subsd %xmm14, %xmm11
    mulsd %xmm2, %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm10, -176(%rbp)

    # left = coef*left + (1-coef)*s2
    movsd -184(%rbp), %xmm10
    mulsd %xmm14, %xmm10
    movsd .Lone(%rip), %xmm11
    subsd %xmm14, %xmm11
    mulsd %xmm2, %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm10, -184(%rbp)

    # Monotonicity check: if (right-s2)*(s2-left) <= 0 then both = s2
    movsd -176(%rbp), %xmm10
    subsd %xmm2, %xmm10
    movsd %xmm2, %xmm11
    subsd -184(%rbp), %xmm11
    mulsd %xmm11, %xmm10
    ucomisd .Lzerod(%rip), %xmm10
    ja .Lkeep

    movsd %xmm2, -176(%rbp)
    movsd %xmm2, -184(%rbp)
.Lkeep:

    # Floors
    cmpl $0, %esi
    jne .Lnot_density
    movsd -48(%rbp), %xmm0    # smalldens
    movsd -176(%rbp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, -176(%rbp)
    movsd -184(%rbp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, -184(%rbp)
    jmp .Lstore_states
.Lnot_density:
    cmpl $4, %esi
    jne .Lstore_states
    movsd -56(%rbp), %xmm0    # smallpres
    movsd -176(%rbp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, -176(%rbp)
    movsd -184(%rbp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, -184(%rbp)

.Lstore_states:
    # left[c+1, var] = -184
    movq -88(%rbp), %rax
    leaq 1(%rdi), %rcx
    imulq $7, %rcx
    addq %rsi, %rcx
    movsd -184(%rbp), %xmm0
    movsd %xmm0, (%rax,%rcx,8)

    # right[c+1, var] = -176
    movq -96(%rbp), %rax
    leaq 1(%rdi), %rcx
    imulq $7, %rcx
    addq %rsi, %rcx
    movsd -176(%rbp), %xmm0
    movsd %xmm0, (%rax,%rcx,8)

    incq %rsi
    cmpq $7, %rsi
    jl .Lrecon_var_loop

    incq %rdi
    movq -8(%rbp), %rax
    cmpq %rax, %rdi
    jle .Lrecon_cell_loop

    # ===== STEP 3 & 4: Riemann + viscosity =====
    xorl %edi, %edi           # face index
.Lface_loop:
    # left state = right[f] (stored index f)
    movq -96(%rbp), %rax      # right base
    movq %rdi, %rcx
    imulq $7, %rcx
    leaq (%rax,%rcx,8), %r8

    # right state = left[f+1]
    movq -88(%rbp), %rax
    leaq 1(%rdi), %rcx
    imulq $7, %rcx
    leaq (%rax,%rcx,8), %r9

    # Load left state (rho,u,v,w,p,gamma,e)
    movsd (%r8), %xmm0
    movsd 8(%r8), %xmm1
    movsd 16(%r8), %xmm2
    movsd 24(%r8), %xmm3
    movsd 32(%r8), %xmm4
    movsd 40(%r8), %xmm5
    movsd 48(%r8), %xmm6
    movsd %xmm0, -192(%rbp)   # rhoL
    movsd %xmm1, -200(%rbp)   # uL
    movsd %xmm2, -208(%rbp)   # vL
    movsd %xmm3, -216(%rbp)   # wL
    movsd %xmm4, -224(%rbp)   # pL
    movsd %xmm5, -232(%rbp)   # gammaL
    movsd %xmm6, -240(%rbp)   # eL (internal energy per volume)

    # Load right state
    movsd (%r9), %xmm0
    movsd 8(%r9), %xmm1
    movsd 16(%r9), %xmm2
    movsd 24(%r9), %xmm3
    movsd 32(%r9), %xmm4
    movsd 40(%r9), %xmm5
    movsd 48(%r9), %xmm6
    movsd %xmm0, -248(%rbp)   # rhoR
    movsd %xmm1, -256(%rbp)   # uR
    movsd %xmm2, -264(%rbp)   # vR
    movsd %xmm3, -272(%rbp)   # wR
    movsd %xmm4, -280(%rbp)   # pR
    movsd %xmm5, -288(%rbp)   # gammaR
    movsd %xmm6, -296(%rbp)   # eR

    # min density/pressure check
    movsd -192(%rbp), %xmm0
    minsd -248(%rbp), %xmm0
    minsd -224(%rbp), %xmm0
    minsd -280(%rbp), %xmm0
    ucomisd -40(%rbp), %xmm0
    jb .Lzero_flux

    # Sound speeds
    movsd -192(%rbp), %xmm0   # rhoL
    movsd -232(%rbp), %xmm1   # gammaL
    mulsd -224(%rbp), %xmm1   # gammaL*pL
    divsd %xmm0, %xmm1
    sqrtsd %xmm1, %xmm14      # aL

    movsd -248(%rbp), %xmm0
    movsd -288(%rbp), %xmm1
    mulsd -280(%rbp), %xmm1
    divsd %xmm0, %xmm1
    sqrtsd %xmm1, %xmm15      # aR

    # SL = min(uL-aL, uR-aR)
    movsd -200(%rbp), %xmm0
    subsd %xmm14, %xmm0
    movsd -256(%rbp), %xmm1
    subsd %xmm15, %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, -304(%rbp)

    # SR = max(uL+aL, uR+aR)
    movsd -200(%rbp), %xmm0
    addsd %xmm14, %xmm0
    movsd -256(%rbp), %xmm1
    addsd %xmm15, %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -312(%rbp)

    # Conserved vectors
    # left
    movsd -192(%rbp), %xmm0
    mulsd -200(%rbp), %xmm0   # rhoL*uL
    movsd %xmm0, -320(%rbp)
    movsd -192(%rbp), %xmm1
    mulsd -208(%rbp), %xmm1   # rhoL*vL
    movsd %xmm1, -328(%rbp)
    movsd -192(%rbp), %xmm2
    mulsd -216(%rbp), %xmm2   # rhoL*wL
    movsd %xmm2, -336(%rbp)
    movsd -200(%rbp), %xmm3
    mulsd %xmm3, %xmm3
    movsd -208(%rbp), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    movsd -216(%rbp), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    mulsd .Lhalf(%rip), %xmm3
    mulsd -192(%rbp), %xmm3
    addsd -240(%rbp), %xmm3   # EL
    movsd %xmm3, -344(%rbp)

    # right
    movsd -248(%rbp), %xmm0
    mulsd -256(%rbp), %xmm0
    movsd %xmm0, -352(%rbp)
    movsd -248(%rbp), %xmm1
    mulsd -264(%rbp), %xmm1
    movsd %xmm1, -360(%rbp)
    movsd -248(%rbp), %xmm2
    mulsd -272(%rbp), %xmm2
    movsd %xmm2, -368(%rbp)
    movsd -256(%rbp), %xmm3
    mulsd %xmm3, %xmm3
    movsd -264(%rbp), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    movsd -272(%rbp), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    mulsd .Lhalf(%rip), %xmm3
    mulsd -248(%rbp), %xmm3
    addsd -296(%rbp), %xmm3
    movsd %xmm3, -376(%rbp)

    # Physical fluxes
    # left: (rhoL*uL, rhoL*uL^2+pL, rhoL*uL*vL, rhoL*uL*wL, (EL+pL)*uL)
    movsd -320(%rbp), %xmm0   # rhoL*uL (mass)
    movsd -320(%rbp), %xmm1
    mulsd -200(%rbp), %xmm1
    addsd -224(%rbp), %xmm1   # x-momentum
    movsd -320(%rbp), %xmm2
    mulsd -208(%rbp), %xmm2   # y-momentum (rhoL*uL*vL)
    movsd -320(%rbp), %xmm3
    mulsd -216(%rbp), %xmm3   # z-momentum
    movsd -344(%rbp), %xmm4
    addsd -224(%rbp), %xmm4
    mulsd -200(%rbp), %xmm4   # energy flux
    movsd %xmm0, -384(%rbp)
    movsd %xmm1, -392(%rbp)
    movsd %xmm2, -400(%rbp)
    movsd %xmm3, -408(%rbp)
    movsd %xmm4, -416(%rbp)

    # right
    movsd -352(%rbp), %xmm0
    movsd -352(%rbp), %xmm1
    mulsd -256(%rbp), %xmm1
    addsd -280(%rbp), %xmm1
    movsd -352(%rbp), %xmm2
    mulsd -264(%rbp), %xmm2
    movsd -352(%rbp), %xmm3
    mulsd -272(%rbp), %xmm3
    movsd -376(%rbp), %xmm4
    addsd -280(%rbp), %xmm4
    mulsd -256(%rbp), %xmm4
    movsd %xmm0, -424(%rbp)
    movsd %xmm1, -432(%rbp)
    movsd %xmm2, -440(%rbp)
    movsd %xmm3, -448(%rbp)
    movsd %xmm4, -456(%rbp)

    # Decide hybrid
    movq -32(%rbp), %rax
    testq %rax, %rax
    je .Lnot_hybrid

    # check shock flags for cells f-1 and f
    movq -24(%rbp), %rax
    movq %rdi, %rcx
    movq (%rax,%rcx,8), %rdx   # shock[f] (cell f-1)
    testq %rdx, %rdx
    jnz .Lhybrid_active
    leaq 1(%rdi), %rcx
    movq (%rax,%rcx,8), %rdx   # shock[f+1] (cell f)
    testq %rdx, %rdx
    jnz .Lhybrid_active
    jmp .Lnot_hybrid

.Lhybrid_active:
    # HLL flux
    # FL = left flux, FR = right flux, UL/UR conserved
    # F = SR*FL - SL*FR + SR*SL*(UL-UR) divided by (SR-SL)
    movsd -312(%rbp), %xmm0   # SR
    mulsd -384(%rbp), %xmm0
    movsd -304(%rbp), %xmm1   # SL
    mulsd -424(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -312(%rbp), %xmm1
    mulsd -304(%rbp), %xmm1
    movsd -320(%rbp), %xmm2
    subsd -352(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd -312(%rbp), %xmm1
    subsd -304(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -464(%rbp)

    movsd -312(%rbp), %xmm0
    mulsd -392(%rbp), %xmm0
    movsd -304(%rbp), %xmm1
    mulsd -432(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -312(%rbp), %xmm1
    mulsd -304(%rbp), %xmm1
    movsd -344(%rbp), %xmm2
    subsd -376(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd -312(%rbp), %xmm1
    subsd -304(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -472(%rbp)

    movsd -312(%rbp), %xmm0
    mulsd -400(%rbp), %xmm0
    movsd -304(%rbp), %xmm1
    mulsd -440(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -312(%rbp), %xmm1
    mulsd -304(%rbp), %xmm1
    movsd -328(%rbp), %xmm2
    subsd -360(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd -312(%rbp), %xmm1
    subsd -304(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -480(%rbp)

    movsd -312(%rbp), %xmm0
    mulsd -408(%rbp), %xmm0
    movsd -304(%rbp), %xmm1
    mulsd -448(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -312(%rbp), %xmm1
    mulsd -304(%rbp), %xmm1
    movsd -336(%rbp), %xmm2
    subsd -368(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd -312(%rbp), %xmm1
    subsd -304(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -488(%rbp)

    movsd -312(%rbp), %xmm0
    mulsd -416(%rbp), %xmm0
    movsd -304(%rbp), %xmm1
    mulsd -456(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -312(%rbp), %xmm1
    mulsd -304(%rbp), %xmm1
    movsd -344(%rbp), %xmm2
    subsd -376(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd -312(%rbp), %xmm1
    subsd -304(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -496(%rbp)
    jmp .Lstore_flux

.Lnot_hybrid:
    # Standard HLLC
    movsd -304(%rbp), %xmm0   # SL
    ucomisd .Lzerod(%rip), %xmm0
    jae .Luse_left_flux
    movsd -312(%rbp), %xmm0   # SR
    ucomisd .Lzerod(%rip), %xmm0
    jb .Luse_right_flux

    # mL = rhoL*(SL-uL)
    movsd -192(%rbp), %xmm0
    movsd -304(%rbp), %xmm1
    subsd -200(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -504(%rbp)   # mL

    # mR = rhoR*(SR-uR)
    movsd -248(%rbp), %xmm0
    movsd -312(%rbp), %xmm1
    subsd -256(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -512(%rbp)   # mR

    # qs = (mR*uR - mL*uL + pL - pR) / (mR - mL)
    movsd -512(%rbp), %xmm0
    mulsd -256(%rbp), %xmm0
    movsd -504(%rbp), %xmm1
    mulsd -200(%rbp), %xmm1
    subsd %xmm1, %xmm0
    addsd -224(%rbp), %xmm0
    subsd -280(%rbp), %xmm0
    movsd -512(%rbp), %xmm1
    subsd -504(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -520(%rbp)   # qs

    # ps = mL*(qs-uL) + pL
    movsd -520(%rbp), %xmm0
    subsd -200(%rbp), %xmm0
    mulsd -504(%rbp), %xmm0
    addsd -224(%rbp), %xmm0
    movsd %xmm0, -528(%rbp)   # ps

    # pick side based on qs
    movsd -520(%rbp), %xmm0
    ucomisd .Lzerod(%rip), %xmm0
    jae .Luse_left_side
    jmp .Luse_right_side

.Luse_left_flux:
    movsd -384(%rbp), %xmm0
    movsd %xmm0, -464(%rbp)
    movsd -392(%rbp), %xmm0
    movsd %xmm0, -472(%rbp)
    movsd -400(%rbp), %xmm0
    movsd %xmm0, -480(%rbp)
    movsd -408(%rbp), %xmm0
    movsd %xmm0, -488(%rbp)
    movsd -416(%rbp), %xmm0
    movsd %xmm0, -496(%rbp)
    jmp .Lstore_flux

.Luse_right_flux:
    movsd -424(%rbp), %xmm0
    movsd %xmm0, -464(%rbp)
    movsd -432(%rbp), %xmm0
    movsd %xmm0, -472(%rbp)
    movsd -440(%rbp), %xmm0
    movsd %xmm0, -480(%rbp)
    movsd -448(%rbp), %xmm0
    movsd %xmm0, -488(%rbp)
    movsd -456(%rbp), %xmm0
    movsd %xmm0, -496(%rbp)
    jmp .Lstore_flux

.Luse_left_side:
    movsd -304(%rbp), %xmm0   # S = SL
    movsd %xmm0, -536(%rbp)
    movsd -200(%rbp), %xmm0
    movsd -224(%rbp), %xmm0
    movsd -192(%rbp), %xmm0
    movsd -320(%rbp), %xmm0
    movsd -344(%rbp), %xmm0
    jmp .Lcompute_star_left

.Luse_right_side:
    movsd -312(%rbp), %xmm0   # S = SR
    movsd %xmm0, -536(%rbp)
    movsd -256(%rbp), %xmm0
    movsd -280(%rbp), %xmm0
    movsd -248(%rbp), %xmm0
    movsd -352(%rbp), %xmm0
    movsd -376(%rbp), %xmm0
    jmp .Lcompute_star_right

.Lcompute_star_left:
    # S = -536, use left state
    movsd -536(%rbp), %xmm5   # S
    movsd -200(%rbp), %xmm1
    movsd %xmm5, %xmm2
    subsd %xmm1, %xmm2        # k = S-uL
    movsd -520(%rbp), %xmm1
    movsd %xmm5, %xmm3
    subsd %xmm1, %xmm3        # d = S-qs
    movsd -192(%rbp), %xmm4
    mulsd %xmm2, %xmm4
    divsd %xmm3, %xmm4        # rho*

    # flux0 = FL0 + S*(rho*-rhoL)
    movsd -384(%rbp), %xmm0
    movsd %xmm4, %xmm1
    subsd -192(%rbp), %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -464(%rbp)

    # flux1 = FL1 + S*(rho*qs - rhoL*uL)
    movsd %xmm4, %xmm0
    mulsd -520(%rbp), %xmm0
    movsd -392(%rbp), %xmm1
    movsd %xmm0, %xmm2
    subsd -320(%rbp), %xmm2
    mulsd %xmm5, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -472(%rbp)

    # flux2 = FL2 + S*(rho*vL - rhoL*vL)
    movsd %xmm4, %xmm0
    mulsd -208(%rbp), %xmm0
    movsd -400(%rbp), %xmm1
    movsd %xmm0, %xmm2
    subsd -328(%rbp), %xmm2
    mulsd %xmm5, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -480(%rbp)

    # flux3 = FL3 + S*(rho*wL - rhoL*wL)
    movsd %xmm4, %xmm0
    mulsd -216(%rbp), %xmm0
    movsd -408(%rbp), %xmm1
    movsd %xmm0, %xmm2
    subsd -336(%rbp), %xmm2
    mulsd %xmm5, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -488(%rbp)

    # energy star = (EL*k + ps*qs - pL*uL) / d
    movsd -344(%rbp), %xmm0
    mulsd %xmm2, %xmm0        # EL*k
    movsd -528(%rbp), %xmm1
    mulsd -520(%rbp), %xmm1   # ps*qs
    addsd %xmm1, %xmm0
    movsd -224(%rbp), %xmm1
    mulsd -200(%rbp), %xmm1
    subsd %xmm1, %xmm0
    divsd %xmm3, %xmm0        # E*

    movsd -416(%rbp), %xmm1   # FL4
    movsd %xmm0, %xmm2
    subsd -344(%rbp), %xmm2
    mulsd %xmm5, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -496(%rbp)
    jmp .Lstore_flux

.Lcompute_star_right:
    # Same but with right side
    movsd -536(%rbp), %xmm5   # S
    movsd -256(%rbp), %xmm1
    movsd %xmm5, %xmm2
    subsd %xmm1, %xmm2        # k = S-uR
    movsd -520(%rbp), %xmm1
    movsd %xmm5, %xmm3
    subsd %xmm1, %xmm3        # d = S-qs
    movsd -248(%rbp), %xmm4
    mulsd %xmm2, %xmm4
    divsd %xmm3, %xmm4        # rho*

    # flux0 = FR0 + S*(rho*-rhoR)
    movsd -424(%rbp), %xmm0
    movsd %xmm4, %xmm1
    subsd -248(%rbp), %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -464(%rbp)

    # flux1 = FR1 + S*(rho*qs - rhoR*uR)
    movsd %xmm4, %xmm0
    mulsd -520(%rbp), %xmm0
    movsd -432(%rbp), %xmm1
    movsd %xmm0, %xmm2
    subsd -352(%rbp), %xmm2
    mulsd %xmm5, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -472(%rbp)

    # flux2 = FR2 + S*(rho*vR - rhoR*vR)
    movsd %xmm4, %xmm0
    mulsd -264(%rbp), %xmm0
    movsd -440(%rbp), %xmm1
    movsd %xmm0, %xmm2
    subsd -360(%rbp), %xmm2
    mulsd %xmm5, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -480(%rbp)

    # flux3 = FR3 + S*(rho*wR - rhoR*wR)
    movsd %xmm4, %xmm0
    mulsd -272(%rbp), %xmm0
    movsd -448(%rbp), %xmm1
    movsd %xmm0, %xmm2
    subsd -368(%rbp), %xmm2
    mulsd %xmm5, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -488(%rbp)

    # energy star = (ER*k + ps*qs - pR*uR) / d
    movsd -376(%rbp), %xmm0
    mulsd %xmm2, %xmm0        # ER*k
    movsd -528(%rbp), %xmm1
    mulsd -520(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -280(%rbp), %xmm1
    mulsd -256(%rbp), %xmm1
    subsd %xmm1, %xmm0
    divsd %xmm3, %xmm0        # E*

    movsd -456(%rbp), %xmm1   # FR4
    movsd %xmm0, %xmm2
    subsd -376(%rbp), %xmm2
    mulsd %xmm5, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -496(%rbp)
    jmp .Lstore_flux

.Lzero_flux:
    xorps %xmm0, %xmm0
    movsd %xmm0, -464(%rbp)
    movsd %xmm0, -472(%rbp)
    movsd %xmm0, -480(%rbp)
    movsd %xmm0, -488(%rbp)
    movsd %xmm0, -496(%rbp)

.Lstore_flux:
    # viscosity if cvisc != 0
    movsd -64(%rbp), %xmm0
    ucomisd .Lzerod(%rip), %xmm0
    je .Lno_visc

    # nu = cvisc * max(uL-uR, 0)
    movsd -200(%rbp), %xmm0
    subsd -256(%rbp), %xmm0
    maxsd .Lzerod(%rip), %xmm0
    mulsd -64(%rbp), %xmm0
    movsd %xmm0, -544(%rbp)   # nu

    # conserved diff A-B
    movsd -192(%rbp), %xmm0
    subsd -248(%rbp), %xmm0
    movsd -320(%rbp), %xmm1
    subsd -352(%rbp), %xmm1
    movsd -328(%rbp), %xmm2
    subsd -360(%rbp), %xmm2
    movsd -336(%rbp), %xmm3
    subsd -368(%rbp), %xmm3
    movsd -344(%rbp), %xmm4
    subsd -376(%rbp), %xmm4

    movsd -544(%rbp), %xmm5
    mulsd %xmm5, %xmm0
    addsd -464(%rbp), %xmm0
    movsd %xmm0, -464(%rbp)
    mulsd %xmm5, %xmm1
    addsd -472(%rbp), %xmm1
    movsd %xmm1, -472(%rbp)
    mulsd %xmm5, %xmm2
    addsd -480(%rbp), %xmm2
    movsd %xmm2, -480(%rbp)
    mulsd %xmm5, %xmm3
    addsd -488(%rbp), %xmm3
    movsd %xmm3, -488(%rbp)
    mulsd %xmm5, %xmm4
    addsd -496(%rbp), %xmm4
    movsd %xmm4, -496(%rbp)

.Lno_visc:
    # store to flux[5*f+v]
    movq -72(%rbp), %rax
    movq %rdi, %rcx
    imulq $5, %rcx
    movsd -464(%rbp), %xmm0
    movsd %xmm0, (%rax,%rcx,8)
    movsd -472(%rbp), %xmm0
    movsd %xmm0, 8(%rax,%rcx,8)
    movsd -480(%rbp), %xmm0
    movsd %xmm0, 16(%rax,%rcx,8)
    movsd -488(%rbp), %xmm0
    movsd %xmm0, 24(%rax,%rcx,8)
    movsd -496(%rbp), %xmm0
    movsd %xmm0, 32(%rax,%rcx,8)

    incq %rdi
    movq -8(%rbp), %rax
    cmpq %rax, %rdi
    jle .Lface_loop

    movq %rbp, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.Labsmask:  .quad 0x7fffffffffffffff
.Lone:      .double 1.0
.Lzerod:    .double 0.0
.Lhalf:     .double 0.5
.Leps:      .double 1.0e-36
.Lsmall:    .double 1.0e-99
.Lc85:      .double 0.85
.Lc10:      .double 0.10
.Lc75:      .double 0.75
.Lc50:      .double 0.50
.Lc13:      .double 1.08333333333333333333
.Lc14:      .double 0.25
.Lc1:       .double 0.1
.Lc3:       .double 0.3
.Lc6:       .double 0.6
.L5:        .double 5.0
.L6:        .double 6.0
.L7:        .double 7.0
.L11:       .double 11.0
