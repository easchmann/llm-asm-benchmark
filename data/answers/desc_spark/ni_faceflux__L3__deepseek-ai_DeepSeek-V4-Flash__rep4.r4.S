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
    subq  $264, %rsp

    # Save arguments
    movq %rdi, %r15          # n
    movq %rsi, %rbx          # q
    movq %rdx, %r12          # shock
    movq %rcx, %r13          # hybrid
    movsd %xmm0, -8(%rbp)    # tiny
    movsd %xmm1, -16(%rbp)   # smalldens
    movsd 16(%rbp), %xmm0
    movsd %xmm0, -24(%rbp)   # smallpres
    movsd 24(%rbp), %xmm0
    movsd %xmm0, -32(%rbp)   # cvisc
    movq 32(%rbp), %r14      # flux

    # Allocate coefficient array: (n+2) doubles, aligned 16
    leaq 8(,%r15,8), %rax    # (n+2)*8
    addq $15, %rax
    andq $-16, %rax
    subq %rax, %rsp
    movq %rsp, %r9           # coef

    # Allocate left/right arrays: each (n+2)*7 doubles, aligned 16
    leaq 8(,%r15,8), %rax    # (n+2)*8
    addq $15, %rax
    andq $-16, %rax
    imulq $14, %rax          # 14*(n+2)*8 for both
    subq %rax, %rsp
    movq %rsp, %r10          # left base
    movq %r10, %r11
    leaq 8(,%r15,8), %rax
    addq $15, %rax
    andq $-16, %rax
    imulq $7, %rax
    addq %rax, %r11          # right base

    # ===== STEP 1: Flattening =====
    movq $-1, %rdi
.Lflatten_loop:
    # p(c-2) at i=c-2, var 4
    leaq -2(%rdi), %rax
    imulq $7, %rax
    addq $21, %rax
    movq %rbx, %r8
    leaq (%r8,%rax,8), %r8
    movsd 32(%r8), %xmm0     # p(c-2)

    leaq -1(%rdi), %rax
    imulq $7, %rax
    addq $21, %rax
    movq %rbx, %r8
    leaq (%r8,%rax,8), %r8
    movsd 32(%r8), %xmm1     # p(c-1)

    movq %rdi, %rax
    imulq $7, %rax
    addq $21, %rax
    movq %rbx, %r8
    leaq (%r8,%rax,8), %r8
    movsd 32(%r8), %xmm2     # p(c)
    movsd 40(%r8), %xmm7     # gamma(c)

    leaq 1(%rdi), %rax
    imulq $7, %rax
    addq $21, %rax
    movq %rbx, %r8
    leaq (%r8,%rax,8), %r8
    movsd 32(%r8), %xmm3     # p(c+1)

    leaq 2(%rdi), %rax
    imulq $7, %rax
    addq $21, %rax
    movq %rbx, %r8
    leaq (%r8,%rax,8), %r8
    movsd 32(%r8), %xmm4     # p(c+2)

    # d = |p(c+1)-p(c-1)|
    movsd %xmm3, %xmm5
    subsd %xmm1, %xmm5
    andpd .Labsmask(%rip), %xmm5

    # denom = max(|p(c+2)-p(c-2)|, 1e-99)
    movsd %xmm4, %xmm6
    subsd %xmm0, %xmm6
    andpd .Labsmask(%rip), %xmm6
    maxsd .Lsmall(%rip), %xmm6

    # b = d/denom
    movsd %xmm5, %xmm6
    divsd %xmm6, %xmm5
    movsd %xmm5, -248(%rbp)  # b

    # z = d / (gamma*p(c))
    movsd %xmm7, %xmm0
    mulsd 32(%r8), %xmm0     # gamma * p(c+2)?? WAIT! We need gamma*p(c)
    # recompute gamma(c)
    movq %rdi, %rax
    imulq $7, %rax
    addq $21, %rax
    movq %rbx, %r8
    leaq (%r8,%rax,8), %r8
    movsd 40(%r8), %xmm7     # gamma(c)
    movsd 32(%r8), %xmm0     # p(c)
    mulsd %xmm7, %xmm0
    movsd -248(%rbp), %xmm6  # b
    divsd %xmm0, %xmm6       # z = b/gamma*p(c)
    movsd %xmm6, -256(%rbp)  # z

    # Get u(c+1) and u(c)
    leaq 1(%rdi), %rax
    imulq $7, %rax
    addq $21, %rax
    movq %rbx, %r8
    leaq (%r8,%rax,8), %r8
    movsd 8(%r8), %xmm0      # u(c+1)

    movq %rdi, %rax
    imulq $7, %rax
    addq $21, %rax
    movq %rbx, %r8
    leaq (%r8,%rax,8), %r8
    movsd 8(%r8), %xmm1      # u(c)

    ucomisd %xmm1, %xmm0
    jae .Lflatten_one

    # coefficient = max( (0.85-b)/0.10, (0.75-z)/0.50 ) clamped
    movsd .Lc85(%rip), %xmm0
    subsd -248(%rbp), %xmm0
    divsd .Lc10(%rip), %xmm0

    movsd .Lc75(%rip), %xmm1
    subsd -256(%rbp), %xmm1
    divsd .Lc50(%rip), %xmm1

    maxsd %xmm1, %xmm0
    maxsd .Lzerod(%rip), %xmm0
    minsd .Lone(%rip), %xmm0
    jmp .Lflatten_store

.Lflatten_one:
    movsd .Lone(%rip), %xmm0

.Lflatten_store:
    leaq 1(%rdi), %rax
    movsd %xmm0, (%r9,%rax,8)

    incq %rdi
    cmpq %r15, %rdi
    jle .Lflatten_loop

    # ===== STEP 2: Reconstruction =====
    movq $-1, %rdi           # cell index c
.Lrecon_cell_loop:
    xorl %esi, %esi          # variable index 0..6
.Lrecon_var_loop:
    # Load s0..s4 for cell c, var v
    leaq -2(%rdi), %rax
    imulq $7, %rax
    addq $21, %rax
    movq %rbx, %r8
    leaq (%r8,%rax,8), %r8
    movsd (%r8,%rsi,8), %xmm0  # s0

    leaq -1(%rdi), %rax
    imulq $7, %rax
    addq $21, %rax
    movq %rbx, %r8
    leaq (%r8,%rax,8), %r8
    movsd (%r8,%rsi,8), %xmm1  # s1

    movq %rdi, %rax
    imulq $7, %rax
    addq $21, %rax
    movq %rbx, %r8
    leaq (%r8,%rax,8), %r8
    movsd (%r8,%rsi,8), %xmm2  # s2

    leaq 1(%rdi), %rax
    imulq $7, %rax
    addq $21, %rax
    movq %rbx, %r8
    leaq (%r8,%rax,8), %r8
    movsd (%r8,%rsi,8), %xmm3  # s3

    leaq 2(%rdi), %rax
    imulq $7, %rax
    addq $21, %rax
    movq %rbx, %r8
    leaq (%r8,%rax,8), %r8
    movsd (%r8,%rsi,8), %xmm4  # s4

    # b1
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
    movsd %xmm5, -256(%rbp)  # b1

    # b2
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
    movsd %xmm5, -264(%rbp)  # b2

    # b3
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
    movsd %xmm5, -272(%rbp)  # b3

    # tau
    movsd -256(%rbp), %xmm0
    subsd -272(%rbp), %xmm0
    andpd .Labsmask(%rip), %xmm0
    movsd %xmm0, -280(%rbp)  # tau

    # c1 = 1 + tau/(b1+1e-36)
    movsd -256(%rbp), %xmm0
    addsd .Leps(%rip), %xmm0
    movsd -280(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    movsd %xmm1, -288(%rbp)  # c1

    movsd -264(%rbp), %xmm0
    addsd .Leps(%rip), %xmm0
    movsd -280(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    movsd %xmm1, -296(%rbp)  # c2

    movsd -272(%rbp), %xmm0
    addsd .Leps(%rip), %xmm0
    movsd -280(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    movsd %xmm1, -304(%rbp)  # c3

    # right weights
    movsd .Lc1(%rip), %xmm7
    mulsd -288(%rbp), %xmm7    # w1r
    movsd .Lc6(%rip), %xmm8
    mulsd -296(%rbp), %xmm8    # w2r
    movsd .Lc3(%rip), %xmm9
    mulsd -304(%rbp), %xmm9    # w3r
    movsd %xmm7, %xmm10
    addsd %xmm8, %xmm10
    addsd %xmm9, %xmm10
    divsd %xmm10, %xmm7
    divsd %xmm10, %xmm8
    divsd %xmm10, %xmm9

    # right = term1+term2+term3
    movsd %xmm0, %xmm10
    addsd %xmm10, %xmm10       # 2s0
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
    movsd %xmm10, -312(%rbp)   # right

    # left weights
    movsd .Lc3(%rip), %xmm7
    mulsd -288(%rbp), %xmm7
    movsd .Lc6(%rip), %xmm8
    mulsd -296(%rbp), %xmm8
    movsd .Lc1(%rip), %xmm9
    mulsd -304(%rbp), %xmm9
    movsd %xmm7, %xmm10
    addsd %xmm8, %xmm10
    addsd %xmm9, %xmm10
    divsd %xmm10, %xmm7
    divsd %xmm10, %xmm8
    divsd %xmm10, %xmm9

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
    movsd %xmm11, -320(%rbp)   # left

    # mix with cell value
    leaq 1(%rdi), %rax
    movsd (%r9,%rax,8), %xmm14 # coef

    movsd -312(%rbp), %xmm10
    mulsd %xmm14, %xmm10
    movsd .Lone(%rip), %xmm11
    subsd %xmm14, %xmm11
    mulsd %xmm2, %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm10, -312(%rbp)

    movsd -320(%rbp), %xmm10
    mulsd %xmm14, %xmm10
    movsd .Lone(%rip), %xmm11
    subsd %xmm14, %xmm11
    mulsd %xmm2, %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm10, -320(%rbp)

    # check monotonicity
    movsd -312(%rbp), %xmm10
    subsd %xmm2, %xmm10
    movsd %xmm2, %xmm11
    subsd -320(%rbp), %xmm11
    mulsd %xmm11, %xmm10
    ucomisd .Lzerod(%rip), %xmm10
    ja .Lkeep
    movsd %xmm2, -312(%rbp)
    movsd %xmm2, -320(%rbp)
.Lkeep:

    # floors
    cmpl $0, %esi
    jne .Lnot_density
    movsd -16(%rbp), %xmm0
    movsd -312(%rbp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, -312(%rbp)
    movsd -320(%rbp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, -320(%rbp)
    jmp .Lstore_states
.Lnot_density:
    cmpl $4, %esi
    jne .Lstore_states
    movsd -24(%rbp), %xmm0
    movsd -312(%rbp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, -312(%rbp)
    movsd -320(%rbp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, -320(%rbp)

.Lstore_states:
    leaq 1(%rdi), %rax
    imulq $7, %rax
    addq %rsi, %rax
    movsd -320(%rbp), %xmm0
    movsd %xmm0, (%r10,%rax,8)

    leaq 1(%rdi), %rax
    imulq $7, %rax
    addq %rsi, %rax
    movsd -312(%rbp), %xmm0
    movsd %xmm0, (%r11,%rax,8)

    incq %rsi
    cmpq $7, %rsi
    jl .Lrecon_var_loop

    incq %rdi
    cmpq %r15, %rdi
    jle .Lrecon_cell_loop

    # ===== STEP 3 & 4: Riemann solver + viscosity =====
    xorl %edi, %edi
.Lface_loop:
    # left state = right of f-1 (index f in right array)
    movq %rdi, %rax
    imulq $7, %rax
    leaq (%r11,%rax,8), %r8

    # right state = left of f (index f+1 in left array)
    leaq 1(%rdi), %rax
    imulq $7, %rax
    leaq (%r10,%rax,8), %r9

    # Load left
    movsd (%r8), %xmm0
    movsd 8(%r8), %xmm1
    movsd 16(%r8), %xmm2
    movsd 24(%r8), %xmm3
    movsd 32(%r8), %xmm4
    movsd 40(%r8), %xmm5
    movsd 48(%r8), %xmm6
    movsd %xmm0, -40(%rbp)
    movsd %xmm1, -48(%rbp)
    movsd %xmm2, -56(%rbp)
    movsd %xmm3, -64(%rbp)
    movsd %xmm4, -72(%rbp)
    movsd %xmm5, -80(%rbp)
    movsd %xmm6, -88(%rbp)

    # Load right
    movsd (%r9), %xmm0
    movsd 8(%r9), %xmm1
    movsd 16(%r9), %xmm2
    movsd 24(%r9), %xmm3
    movsd 32(%r9), %xmm4
    movsd 40(%r9), %xmm5
    movsd 48(%r9), %xmm6
    movsd %xmm0, -96(%rbp)
    movsd %xmm1, -104(%rbp)
    movsd %xmm2, -112(%rbp)
    movsd %xmm3, -120(%rbp)
    movsd %xmm4, -128(%rbp)
    movsd %xmm5, -136(%rbp)
    movsd %xmm6, -144(%rbp)

    # min density/pressure check
    movsd -40(%rbp), %xmm0
    minsd -96(%rbp), %xmm0
    minsd -72(%rbp), %xmm0
    minsd -128(%rbp), %xmm0
    ucomisd -8(%rbp), %xmm0
    jb .Lzero_flux

    # sound speeds
    movsd -40(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    mulsd -72(%rbp), %xmm1
    divsd %xmm0, %xmm1
    sqrtsd %xmm1, %xmm14      # aL

    movsd -96(%rbp), %xmm0
    movsd -136(%rbp), %xmm1
    mulsd -128(%rbp), %xmm1
    divsd %xmm0, %xmm1
    sqrtsd %xmm1, %xmm15      # aR

    # SL, SR
    movsd -48(%rbp), %xmm0
    subsd %xmm14, %xmm0
    movsd -104(%rbp), %xmm1
    subsd %xmm15, %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, -152(%rbp)

    movsd -48(%rbp), %xmm0
    addsd %xmm14, %xmm0
    movsd -104(%rbp), %xmm1
    addsd %xmm15, %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -160(%rbp)

    # conserved vectors
    # left
    movsd -40(%rbp), %xmm0
    movsd -48(%rbp), %xmm1
    mulsd %xmm1, %xmm0         # rhoL*uL
    movsd -40(%rbp), %xmm2
    mulsd -56(%rbp), %xmm2     # rhoL*vL
    movsd -40(%rbp), %xmm3
    mulsd -64(%rbp), %xmm3     # rhoL*wL
    movsd -48(%rbp), %xmm4
    mulsd %xmm4, %xmm4
    movsd -56(%rbp), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    movsd -64(%rbp), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    mulsd .Lhalf(%rip), %xmm4
    mulsd -40(%rbp), %xmm4
    addsd -88(%rbp), %xmm4
    movsd %xmm0, -168(%rbp)
    movsd %xmm2, -176(%rbp)
    movsd %xmm3, -184(%rbp)
    movsd %xmm4, -192(%rbp)

    # right
    movsd -96(%rbp), %xmm0
    movsd -104(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -96(%rbp), %xmm2
    mulsd -112(%rbp), %xmm2
    movsd -96(%rbp), %xmm3
    mulsd -120(%rbp), %xmm3
    movsd -104(%rbp), %xmm4
    mulsd %xmm4, %xmm4
    movsd -112(%rbp), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    movsd -120(%rbp), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    mulsd .Lhalf(%rip), %xmm4
    mulsd -96(%rbp), %xmm4
    addsd -144(%rbp), %xmm4
    movsd %xmm0, -200(%rbp)
    movsd %xmm2, -208(%rbp)
    movsd %xmm3, -216(%rbp)
    movsd %xmm4, -224(%rbp)

    # physical fluxes
    # left
    movsd -168(%rbp), %xmm0    # rhoL*uL
    movsd -48(%rbp), %xmm1
    mulsd -168(%rbp), %xmm1
    addsd -72(%rbp), %xmm1     # rhoL*uL^2+pL
    movsd -48(%rbp), %xmm2
    mulsd -176(%rbp), %xmm2
    movsd -48(%rbp), %xmm3
    mulsd -184(%rbp), %xmm3
    movsd -192(%rbp), %xmm4
    addsd -72(%rbp), %xmm4
    mulsd -48(%rbp), %xmm4
    movsd %xmm0, -232(%rbp)
    movsd %xmm1, -240(%rbp)
    movsd %xmm2, -248(%rbp)
    movsd %xmm3, -256(%rbp)
    movsd %xmm4, -264(%rbp)

    # right
    movsd -200(%rbp), %xmm0
    movsd -104(%rbp), %xmm1
    mulsd -200(%rbp), %xmm1
    addsd -128(%rbp), %xmm1
    movsd -104(%rbp), %xmm2
    mulsd -208(%rbp), %xmm2
    movsd -104(%rbp), %xmm3
    mulsd -216(%rbp), %xmm3
    movsd -224(%rbp), %xmm4
    addsd -128(%rbp), %xmm4
    mulsd -104(%rbp), %xmm4
    movsd %xmm0, -272(%rbp)
    movsd %xmm1, -280(%rbp)
    movsd %xmm2, -288(%rbp)
    movsd %xmm3, -296(%rbp)
    movsd %xmm4, -304(%rbp)

    # decide hybrid
    cmpq $0, %r13
    je .Lnot_hybrid

    movq %rdi, %rax
    movq (%r12,%rax,8), %rax
    testq %rax, %rax
    jnz .Lhybrid_active
    leaq 1(%rdi), %rax
    movq (%r12,%rax,8), %rax
    testq %rax, %rax
    jnz .Lhybrid_active
    jmp .Lnot_hybrid

.Lhybrid_active:
    movsd -152(%rbp), %xmm0
    ucomisd .Lzerod(%rip), %xmm0
    ja .Luse_left_flux
    movsd -160(%rbp), %xmm0
    ucomisd .Lzerod(%rip), %xmm0
    jb .Luse_right_flux

    # HLL: F = (SR*FL - SL*FR + SR*SL*(UL-UR))/(SR-SL)
    movsd -160(%rbp), %xmm0
    mulsd -232(%rbp), %xmm0
    movsd -152(%rbp), %xmm1
    mulsd -272(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -160(%rbp), %xmm1
    mulsd -152(%rbp), %xmm1
    movsd -168(%rbp), %xmm2
    subsd -200(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd -160(%rbp), %xmm1
    subsd -152(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -312(%rbp)

    movsd -160(%rbp), %xmm0
    mulsd -240(%rbp), %xmm0
    movsd -152(%rbp), %xmm1
    mulsd -280(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -160(%rbp), %xmm1
    mulsd -152(%rbp), %xmm1
    movsd -192(%rbp), %xmm2
    subsd -224(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd -160(%rbp), %xmm1
    subsd -152(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -320(%rbp)

    movsd -160(%rbp), %xmm0
    mulsd -248(%rbp), %xmm0
    movsd -152(%rbp), %xmm1
    mulsd -288(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -160(%rbp), %xmm1
    mulsd -152(%rbp), %xmm1
    movsd -176(%rbp), %xmm2
    subsd -208(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd -160(%rbp), %xmm1
    subsd -152(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -328(%rbp)

    movsd -160(%rbp), %xmm0
    mulsd -256(%rbp), %xmm0
    movsd -152(%rbp), %xmm1
    mulsd -296(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -160(%rbp), %xmm1
    mulsd -152(%rbp), %xmm1
    movsd -184(%rbp), %xmm2
    subsd -216(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd -160(%rbp), %xmm1
    subsd -152(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -336(%rbp)

    movsd -160(%rbp), %xmm0
    mulsd -264(%rbp), %xmm0
    movsd -152(%rbp), %xmm1
    mulsd -304(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -160(%rbp), %xmm1
    mulsd -152(%rbp), %xmm1
    movsd -192(%rbp), %xmm2
    subsd -224(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd -160(%rbp), %xmm1
    subsd -152(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -344(%rbp)
    jmp .Lstore_flux

.Lnot_hybrid:
    movsd -152(%rbp), %xmm0
    ucomisd .Lzerod(%rip), %xmm0
    jae .Luse_left_flux
    movsd -160(%rbp), %xmm0
    ucomisd .Lzerod(%rip), %xmm0
    jb .Luse_right_flux

    # mL, mR
    movsd -40(%rbp), %xmm0
    movsd -152(%rbp), %xmm1
    subsd -48(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -352(%rbp)   # mL

    movsd -96(%rbp), %xmm0
    movsd -160(%rbp), %xmm1
    subsd -104(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -360(%rbp)   # mR

    # qs
    movsd -360(%rbp), %xmm0
    mulsd -104(%rbp), %xmm0
    movsd -352(%rbp), %xmm1
    mulsd -48(%rbp), %xmm1
    subsd %xmm1, %xmm0
    addsd -72(%rbp), %xmm0
    subsd -128(%rbp), %xmm0
    movsd -360(%rbp), %xmm1
    subsd -352(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -368(%rbp)   # qs

    # ps
    movsd -368(%rbp), %xmm0
    subsd -48(%rbp), %xmm0
    mulsd -352(%rbp), %xmm0
    addsd -72(%rbp), %xmm0
    movsd %xmm0, -376(%rbp)   # ps

    # pick side
    movsd -368(%rbp), %xmm0
    ucomisd .Lzerod(%rip), %xmm0
    jae .Luse_left_side
    jmp .Luse_right_side

.Luse_left_flux:
    movsd -232(%rbp), %xmm0
    movsd %xmm0, -312(%rbp)
    movsd -240(%rbp), %xmm0
    movsd %xmm0, -320(%rbp)
    movsd -248(%rbp), %xmm0
    movsd %xmm0, -328(%rbp)
    movsd -256(%rbp), %xmm0
    movsd %xmm0, -336(%rbp)
    movsd -264(%rbp), %xmm0
    movsd %xmm0, -344(%rbp)
    jmp .Lstore_flux

.Luse_right_flux:
    movsd -272(%rbp), %xmm0
    movsd %xmm0, -312(%rbp)
    movsd -280(%rbp), %xmm0
    movsd %xmm0, -320(%rbp)
    movsd -288(%rbp), %xmm0
    movsd %xmm0, -328(%rbp)
    movsd -296(%rbp), %xmm0
    movsd %xmm0, -336(%rbp)
    movsd -304(%rbp), %xmm0
    movsd %xmm0, -344(%rbp)
    jmp .Lstore_flux

.Luse_left_side:
    movsd -152(%rbp), %xmm0
    movsd %xmm0, -384(%rbp)   # S
    jmp .Lcompute_star

.Luse_right_side:
    movsd -160(%rbp), %xmm0
    movsd %xmm0, -384(%rbp)   # S
    jmp .Lcompute_star

.Lcompute_star:
    movsd -384(%rbp), %xmm5   # S
    movsd -48(%rbp), %xmm1
    movsd %xmm5, %xmm2
    subsd %xmm1, %xmm2        # k = S-uL

    movsd -368(%rbp), %xmm1
    movsd %xmm5, %xmm3
    subsd %xmm1, %xmm3        # d = S-qs

    movsd -40(%rbp), %xmm4
    mulsd %xmm2, %xmm4
    divsd %xmm3, %xmm4        # rho*

    # flux0 = F0 + S*(rho*-rhoL)
    movsd -232(%rbp), %xmm0
    movsd %xmm4, %xmm1
    subsd -40(%rbp), %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -312(%rbp)

    # flux1 = F1 + S*(rho*qs - rhoL*uL)
    movsd %xmm4, %xmm0
    mulsd -368(%rbp), %xmm0
    movsd -240(%rbp), %xmm1
    movsd %xmm0, %xmm2
    subsd -168(%rbp), %xmm2
    mulsd %xmm5, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -320(%rbp)

    # flux2
    movsd %xmm4, %xmm0
    mulsd -56(%rbp), %xmm0
    movsd -248(%rbp), %xmm1
    movsd %xmm0, %xmm2
    subsd -176(%rbp), %xmm2
    mulsd %xmm5, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -328(%rbp)

    # flux3
    movsd %xmm4, %xmm0
    mulsd -64(%rbp), %xmm0
    movsd -256(%rbp), %xmm1
    movsd %xmm0, %xmm2
    subsd -184(%rbp), %xmm2
    mulsd %xmm5, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -336(%rbp)

    # energy
    movsd -192(%rbp), %xmm0   # EL
    # recompute k
    movsd -384(%rbp), %xmm1
    subsd -48(%rbp), %xmm1    # k
    movsd -192(%rbp), %xmm0
    mulsd %xmm1, %xmm0        # EL*k
    movsd -376(%rbp), %xmm1
    mulsd -368(%rbp), %xmm1   # ps*qs
    addsd %xmm1, %xmm0
    movsd -72(%rbp), %xmm1
    mulsd -48(%rbp), %xmm1    # pL*uL
    subsd %xmm1, %xmm0
    movsd %xmm3, %xmm1        # d
    divsd %xmm1, %xmm0        # E*

    movsd -264(%rbp), %xmm1   # FL4
    movsd %xmm0, %xmm2
    subsd -192(%rbp), %xmm2
    mulsd %xmm5, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -344(%rbp)
    jmp .Lstore_flux

.Lzero_flux:
    xorps %xmm0, %xmm0
    movsd %xmm0, -312(%rbp)
    movsd %xmm0, -320(%rbp)
    movsd %xmm0, -328(%rbp)
    movsd %xmm0, -336(%rbp)
    movsd %xmm0, -344(%rbp)

.Lstore_flux:
    # viscosity
    movsd -32(%rbp), %xmm0
    ucomisd .Lzerod(%rip), %xmm0
    je .Lno_visc

    movsd -48(%rbp), %xmm0
    subsd -104(%rbp), %xmm0
    maxsd .Lzerod(%rip), %xmm0
    mulsd -32(%rbp), %xmm0
    movsd %xmm0, -392(%rbp)

    # conserved difference A-B
    movsd -40(%rbp), %xmm0
    subsd -96(%rbp), %xmm0
    movsd -168(%rbp), %xmm1
    subsd -200(%rbp), %xmm1
    movsd -176(%rbp), %xmm2
    subsd -208(%rbp), %xmm2
    movsd -184(%rbp), %xmm3
    subsd -216(%rbp), %xmm3
    movsd -192(%rbp), %xmm4
    subsd -224(%rbp), %xmm4

    movsd -392(%rbp), %xmm5
    mulsd %xmm5, %xmm0
    addsd -312(%rbp), %xmm0
    movsd %xmm0, -312(%rbp)
    mulsd %xmm5, %xmm1
    addsd -320(%rbp), %xmm1
    movsd %xmm1, -320(%rbp)
    mulsd %xmm5, %xmm2
    addsd -328(%rbp), %xmm2
    movsd %xmm2, -328(%rbp)
    mulsd %xmm5, %xmm3
    addsd -336(%rbp), %xmm3
    movsd %xmm3, -336(%rbp)
    mulsd %xmm5, %xmm4
    addsd -344(%rbp), %xmm4
    movsd %xmm4, -344(%rbp)

.Lno_visc:
    # store to flux
    movq %rdi, %rax
    imulq $5, %rax
    leaq (%r14,%rax,8), %r8
    movsd -312(%rbp), %xmm0
    movsd %xmm0, (%r8)
    movsd -320(%rbp), %xmm0
    movsd %xmm0, 8(%r8)
    movsd -328(%rbp), %xmm0
    movsd %xmm0, 16(%r8)
    movsd -336(%rbp), %xmm0
    movsd %xmm0, 24(%r8)
    movsd -344(%rbp), %xmm0
    movsd %xmm0, 32(%r8)

    incq %rdi
    cmpq %r15, %rdi
    jle .Lface_loop

    # restore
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
.Lc13:      .double 1.08333333333333333333   # 13/12
.Lc14:      .double 0.25
.Lc1:       .double 0.1
.Lc3:       .double 0.3
.Lc6:       .double 0.6
.L5:        .double 5.0
.L6:        .double 6.0
.L7:        .double 7.0
.L11:       .double 11.0
