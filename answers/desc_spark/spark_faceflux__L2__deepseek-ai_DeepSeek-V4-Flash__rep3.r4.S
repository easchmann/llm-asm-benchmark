.arch sse2
.globl spark_faceflux
.text

spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $560, %rsp

    # Store arguments
    movq %rdi, -8(%rbp)      # n
    movq %rsi, -16(%rbp)     # q
    movq %rdx, -24(%rbp)     # shock
    movl %ecx, -32(%rbp)     # hybrid
    movsd %xmm0, -40(%rbp)   # tiny
    movsd %xmm1, -48(%rbp)   # smalldens
    movsd 16(%rbp), %xmm0
    movsd %xmm0, -56(%rbp)   # smallpres
    movsd 24(%rbp), %xmm0
    movsd %xmm0, -64(%rbp)   # cvisc
    movq 32(%rbp), %rax
    movq %rax, -72(%rbp)     # flux

    # Compute sizes:
    # flatten size = (n+2)*8
    movq -8(%rbp), %rax
    addq $2, %rax
    shlq $3, %rax
    movq %rax, -80(%rbp)     # flatten_bytes
    # Q size = (n+2)*7*8
    movq -8(%rbp), %rax
    addq $2, %rax
    imulq $56, %rax
    movq %rax, -88(%rbp)     # Q_bytes

    # Allocate workspace: flatten, Qplus, Qminus
    movq -80(%rbp), %rax
    movq -88(%rbp), %rcx
    leaq (%rax,%rcx,2), %rax
    subq %rax, %rsp
    movq %rsp, %rbx          # flatten base
    addq -80(%rbp), %rbx
    movq %rbx, %r12          # Qplus base
    addq -88(%rbp), %rbx
    movq %rbx, %r13          # Qminus base

    # ---------- Flattening ----------
    movq -8(%rbp), %rax
    leaq 2(%rax), %rcx       # n+2 iterations
    xorq %r14, %r14          # idx = C+1 (1..n+1)

.Lflatten_loop:
    movq %r14, %r15
    subq $1, %r15            # C = idx-1

    # Compute f~ for j = C-1, C, C+1 and store in temps
    # We'll use %xmm0-%xmm3 for f~ values
    # For j = C-1:
    movq %r15, %rax
    subq $1, %rax            # j = C-1
    call compute_ft
    movsd %xmm0, -96(%rbp)   # ft1

    # For j = C:
    movq %r15, %rax          # j = C
    call compute_ft
    movsd %xmm0, -104(%rbp)  # ft2

    # For j = C+1:
    movq %r15, %rax
    addq $1, %rax            # j = C+1
    call compute_ft
    movsd %xmm0, -112(%rbp)  # ft3

    # f_C = min(ft1, ft2, ft3)
    movsd -96(%rbp), %xmm0
    minsd -104(%rbp), %xmm0
    minsd -112(%rbp), %xmm0
    movq %rsp, %rax
    movsd %xmm0, (%rax,%r14,8)

    incq %r14
    movq -8(%rbp), %rax
    addq $2, %rax
    cmpq %rax, %r14
    jl .Lflatten_loop

    # ---------- Reconstruction ----------
    movq -8(%rbp), %rax
    leaq 2(%rax), %rcx       # n+2 iterations (C=-1..n)
    xorq %r14, %r14          # C+1

.Lrecon_loop:
    movq %r14, %r15
    subq $1, %r15            # C

    # f_C
    movq %rsp, %rax
    movsd (%rax,%r14,8), %xmm13

    # Loop over 7 variables
    xorl %ebx, %ebx
.Lvar_loop:
    movq -16(%rbp), %rsi

    # Load q_{-2} ... q_2 for variable %rbx
    leaq -2(%r15), %rax
    addq $4, %rax
    imulq $7, %rax
    addq %rbx, %rax
    movsd (%rsi,%rax,8), %xmm0   # qm2
    leaq -1(%r15), %rax
    addq $4, %rax
    imulq $7, %rax
    addq %rbx, %rax
    movsd (%rsi,%rax,8), %xmm1   # qm1
    leaq 0(%r15), %rax
    addq $4, %rax
    imulq $7, %rax
    addq %rbx, %rax
    movsd (%rsi,%rax,8), %xmm2   # q0
    leaq 1(%r15), %rax
    addq $4, %rax
    imulq $7, %rax
    addq %rbx, %rax
    movsd (%rsi,%rax,8), %xmm3   # q1
    leaq 2(%r15), %rax
    addq $4, %rax
    imulq $7, %rax
    addq %rbx, %rax
    movsd (%rsi,%rax,8), %xmm4   # q2

    # Store q values for reuse
    movsd %xmm0, -120(%rbp)
    movsd %xmm1, -128(%rbp)
    movsd %xmm2, -136(%rbp)
    movsd %xmm3, -144(%rbp)
    movsd %xmm4, -152(%rbp)

    # P1 = 1/3 qm2 - 7/6 qm1 + 11/6 q0
    movsd .Lonethird(%rip), %xmm5
    mulsd %xmm0, %xmm5
    movsd .Lseven6th(%rip), %xmm6
    mulsd %xmm1, %xmm6
    subsd %xmm6, %xmm5
    movsd .Leleven6th(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -160(%rbp)  # P1

    # P2 = -1/6 qm1 + 5/6 q0 + 1/3 q1
    movsd .Lone6th(%rip), %xmm6
    mulsd %xmm1, %xmm6
    xorpd %xmm5, %xmm5
    subsd %xmm6, %xmm5
    movsd .Lfive6th(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd .Lonethird(%rip), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -168(%rbp)  # P2

    # P3 = 1/3 q0 + 5/6 q1 - 1/6 q2
    movsd .Lonethird(%rip), %xmm5
    mulsd %xmm2, %xmm5
    movsd .Lfive6th(%rip), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    movsd .Lone6th(%rip), %xmm6
    mulsd %xmm4, %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm5, -176(%rbp)  # P3

    # M1 = -1/6 qm2 + 5/6 qm1 + 1/3 q0
    movsd -120(%rbp), %xmm5
    movsd .Lone6th(%rip), %xmm6
    mulsd %xmm5, %xmm6
    xorpd %xmm5, %xmm5
    subsd %xmm6, %xmm5
    movsd -128(%rbp), %xmm0
    movsd .Lfive6th(%rip), %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm6, %xmm5
    movsd -136(%rbp), %xmm0
    movsd .Lonethird(%rip), %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -184(%rbp)  # M1

    # M2 = 1/3 qm1 + 5/6 q0 - 1/6 q1
    movsd -128(%rbp), %xmm5
    movsd .Lonethird(%rip), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, %xmm5
    movsd -136(%rbp), %xmm0
    movsd .Lfive6th(%rip), %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm6, %xmm5
    movsd -144(%rbp), %xmm0
    movsd .Lone6th(%rip), %xmm6
    mulsd %xmm0, %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm5, -192(%rbp)  # M2

    # M3 = 11/6 q0 - 7/6 q1 + 1/3 q2
    movsd -136(%rbp), %xmm5
    movsd .Leleven6th(%rip), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, %xmm5
    movsd -144(%rbp), %xmm0
    movsd .Lseven6th(%rip), %xmm6
    mulsd %xmm0, %xmm6
    subsd %xmm6, %xmm5
    movsd -152(%rbp), %xmm0
    movsd .Lonethird(%rip), %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -200(%rbp)  # M3

    # Reload q values
    movsd -120(%rbp), %xmm0  # qm2
    movsd -128(%rbp), %xmm1  # qm1
    movsd -136(%rbp), %xmm2  # q0
    movsd -144(%rbp), %xmm3  # q1
    movsd -152(%rbp), %xmm4  # q2

    # beta1 = 13/12 (qm2-2qm1+q0)^2 + 1/4 (qm2-4qm1+3q0)^2
    movsd %xmm1, %xmm5
    addpd %xmm1, %xmm5       # 2*qm1
    movsd %xmm0, %xmm6
    subsd %xmm5, %xmm6
    addsd %xmm2, %xmm6
    mulsd .Lthirteen12(%rip), %xmm6
    mulsd %xmm6, %xmm6
    movsd %xmm6, %xmm7
    movsd .Lfour(%rip), %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm0, %xmm6
    subsd %xmm5, %xmm6
    movsd .Lthree(%rip), %xmm5
    mulsd %xmm2, %xmm5
    addsd %xmm5, %xmm6
    mulsd .Lquarter(%rip), %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm7, %xmm6
    movsd %xmm6, -208(%rbp)  # beta1

    # beta2 = 13/12 (qm1-2q0+q1)^2 + 1/4 (qm1-q1)^2
    movsd %xmm2, %xmm5
    addpd %xmm2, %xmm5       # 2*q0
    movsd %xmm1, %xmm6
    subsd %xmm5, %xmm6
    addsd %xmm3, %xmm6
    mulsd .Lthirteen12(%rip), %xmm6
    mulsd %xmm6, %xmm6
    movsd %xmm6, %xmm7
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    mulsd .Lquarter(%rip), %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm7, %xmm6
    movsd %xmm6, -216(%rbp)  # beta2

    # beta3 = 13/12 (q0-2q1+q2)^2 + 1/4 (3q0-4q1+q2)^2
    movsd %xmm3, %xmm5
    addpd %xmm3, %xmm5       # 2*q1
    movsd %xmm2, %xmm6
    subsd %xmm5, %xmm6
    addsd %xmm4, %xmm6
    mulsd .Lthirteen12(%rip), %xmm6
    mulsd %xmm6, %xmm6
    movsd %xmm6, %xmm7
    movsd .Lthree(%rip), %xmm5
    mulsd %xmm2, %xmm5
    movsd .Lfour(%rip), %xmm6
    mulsd %xmm3, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    mulsd .Lquarter(%rip), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm7, %xmm5
    movsd %xmm5, -224(%rbp)  # beta3

    # tau5 = |beta1 - beta3|
    movsd -208(%rbp), %xmm5
    subsd -224(%rbp), %xmm5
    andpd .Labsmask(%rip), %xmm5
    movsd %xmm5, -232(%rbp)  # tau5

    # Compute plus weights (g+ = 0.1, 0.6, 0.3)
    movsd -208(%rbp), %xmm0
    addsd .Leps(%rip), %xmm0
    movsd -232(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    mulsd .Lp1(%rip), %xmm1
    movsd %xmm1, -240(%rbp)  # alpha+1

    movsd -216(%rbp), %xmm0
    addsd .Leps(%rip), %xmm0
    movsd -232(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    mulsd .Lp2(%rip), %xmm1
    movsd %xmm1, -248(%rbp)

    movsd -224(%rbp), %xmm0
    addsd .Leps(%rip), %xmm0
    movsd -232(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    mulsd .Lp3(%rip), %xmm1
    movsd %xmm1, -256(%rbp)

    # Sum and normalize
    movsd -240(%rbp), %xmm0
    addsd -248(%rbp), %xmm0
    addsd -256(%rbp), %xmm0
    movsd -240(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -240(%rbp)
    movsd -248(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -248(%rbp)
    movsd -256(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -256(%rbp)

    # q+ = f*sum + (1-f)*q0
    movsd -160(%rbp), %xmm0
    mulsd -240(%rbp), %xmm0
    movsd -168(%rbp), %xmm1
    mulsd -248(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -176(%rbp), %xmm1
    mulsd -256(%rbp), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm13, %xmm0
    movsd -136(%rbp), %xmm1  # q0
    movsd .Lone(%rip), %xmm2
    subsd %xmm13, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movq %r12, %rax
    movq %r14, %rcx
    imulq $7, %rcx
    addq %rbx, %rcx
    movsd %xmm0, (%rax,%rcx,8)

    # Minus weights (g- = 0.3, 0.6, 0.1)
    movsd -208(%rbp), %xmm0
    addsd .Leps(%rip), %xmm0
    movsd -232(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    mulsd .Lp3(%rip), %xmm1
    movsd %xmm1, -264(%rbp)

    movsd -216(%rbp), %xmm0
    addsd .Leps(%rip), %xmm0
    movsd -232(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    mulsd .Lp2(%rip), %xmm1
    movsd %xmm1, -272(%rbp)

    movsd -224(%rbp), %xmm0
    addsd .Leps(%rip), %xmm0
    movsd -232(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    mulsd .Lp1(%rip), %xmm1
    movsd %xmm1, -280(%rbp)

    # Sum and normalize
    movsd -264(%rbp), %xmm0
    addsd -272(%rbp), %xmm0
    addsd -280(%rbp), %xmm0
    movsd -264(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -264(%rbp)
    movsd -272(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -272(%rbp)
    movsd -280(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -280(%rbp)

    # q- = f*sum + (1-f)*q0
    movsd -184(%rbp), %xmm0
    mulsd -264(%rbp), %xmm0
    movsd -192(%rbp), %xmm1
    mulsd -272(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -200(%rbp), %xmm1
    mulsd -280(%rbp), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm13, %xmm0
    movsd -136(%rbp), %xmm1
    movsd .Lone(%rip), %xmm2
    subsd %xmm13, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movq %r13, %rax
    movq %r14, %rcx
    imulq $7, %rcx
    addq %rbx, %rcx
    movsd %xmm0, (%rax,%rcx,8)

    incq %rbx
    cmpq $7, %rbx
    jl .Lvar_loop

    incq %r14
    movq -8(%rbp), %rax
    addq $2, %rax
    cmpq %rax, %r14
    jl .Lrecon_loop

    # ---------- Face loop ----------
    xorq %r14, %r14          # f
.Lface_loop:
    movq -8(%rbp), %rax
    cmpq %rax, %r14
    jge .Lface_done

    # A = f-1, B = f
    movq %r14, %r15
    subq $1, %r15            # A

    # Load V_L = Qplus_A
    movq %r15, %rax
    addq $1, %rax
    imulq $7, %rax
    movq %r12, %rdx
    leaq (%rdx,%rax,8), %rdx
    movsd (%rdx), %xmm0       # rhoL
    movsd 8(%rdx), %xmm1      # uL
    movsd 16(%rdx), %xmm2     # vL
    movsd 24(%rdx), %xmm3     # wL
    movsd 32(%rdx), %xmm4     # pL
    movsd 40(%rdx), %xmm5     # gammaL
    movsd 48(%rdx), %xmm6     # epsL

    # Load V_R = Qminus_B
    movq %r14, %rax
    addq $1, %rax
    imulq $7, %rax
    movq %r13, %rsi
    leaq (%rsi,%rax,8), %rsi
    movsd (%rsi), %xmm7       # rhoR
    movsd 8(%rsi), %xmm8      # uR
    movsd 16(%rsi), %xmm9     # vR
    movsd 24(%rsi), %xmm10    # wR
    movsd 32(%rsi), %xmm11    # pR
    movsd 40(%rsi), %xmm12    # gammaR
    movsd 48(%rsi), %xmm13    # epsR

    # Clamp densities and pressures
    movsd -48(%rbp), %xmm14
    maxsd %xmm14, %xmm0
    maxsd %xmm14, %xmm7
    movsd -56(%rbp), %xmm14
    maxsd %xmm14, %xmm4
    maxsd %xmm14, %xmm11

    # Save V_L and V_R for viscosity
    movsd %xmm0, -288(%rbp)
    movsd %xmm1, -296(%rbp)
    movsd %xmm2, -304(%rbp)
    movsd %xmm3, -312(%rbp)
    movsd %xmm4, -320(%rbp)
    movsd %xmm5, -328(%rbp)
    movsd %xmm6, -336(%rbp)
    movsd %xmm7, -344(%rbp)
    movsd %xmm8, -352(%rbp)
    movsd %xmm9, -360(%rbp)
    movsd %xmm10, -368(%rbp)
    movsd %xmm11, -376(%rbp)
    movsd %xmm12, -384(%rbp)
    movsd %xmm13, -392(%rbp)

    # H = (shock_A != 0) or (shock_B != 0)
    movq -24(%rbp), %rsi
    movq %r15, %rax
    addq $1, %rax
    movq (%rsi,%rax,8), %rax
    testq %rax, %rax
    jne .Lshock_true
    movq %r14, %rax
    addq $1, %rax
    movq (%rsi,%rax,8), %rax
    testq %rax, %rax
    jne .Lshock_true
    xorl %ecx, %ecx
    jmp .Lshock_done
.Lshock_true:
    movl $1, %ecx
.Lshock_done:
    movl %ecx, -396(%rbp)    # H

    # Tiny check
    movsd -40(%rbp), %xmm14
    ucomisd %xmm14, %xmm0
    jbe .Lzero_flux
    ucomisd %xmm14, %xmm7
    jbe .Lzero_flux
    ucomisd %xmm14, %xmm4
    jbe .Lzero_flux
    ucomisd %xmm14, %xmm11
    jbe .Lzero_flux

    # ----- Riemann solver variables -----
    # aL2 = gammaL*pL/rhoL
    movsd %xmm5, %xmm14
    mulsd %xmm4, %xmm14
    divsd %xmm0, %xmm14
    movsd %xmm14, -408(%rbp)
    # aR2
    movsd %xmm12, %xmm14
    mulsd %xmm11, %xmm14
    divsd %xmm7, %xmm14
    movsd %xmm14, -416(%rbp)
    # cL, cR
    movsd -408(%rbp), %xmm14
    sqrtsd %xmm14, %xmm14
    movsd %xmm14, -424(%rbp)  # cL
    movsd -416(%rbp), %xmm14
    sqrtsd %xmm14, %xmm14
    movsd %xmm14, -432(%rbp)  # cR

    # SL = min(uL-cL, uR-cR)
    movsd %xmm1, %xmm14
    subsd -424(%rbp), %xmm14
    movsd %xmm8, %xmm15
    subsd -432(%rbp), %xmm15
    minsd %xmm15, %xmm14
    movsd %xmm14, -440(%rbp)  # SL

    # SR = max(uL+cL, uR+cR)
    movsd %xmm1, %xmm14
    addsd -424(%rbp), %xmm14
    movsd %xmm8, %xmm15
    addsd -432(%rbp), %xmm15
    maxsd %xmm15, %xmm14
    movsd %xmm14, -448(%rbp)  # SR

    # EL = 0.5*rhoL*(uL^2+vL^2+wL^2)+epsL
    movsd %xmm1, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm2, %xmm15
    mulsd %xmm2, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm3, %xmm15
    mulsd %xmm3, %xmm15
    addsd %xmm15, %xmm14
    mulsd .Lhalf(%rip), %xmm14
    mulsd %xmm0, %xmm14
    addsd %xmm6, %xmm14
    movsd %xmm14, -456(%rbp)  # EL

    # ER
    movsd %xmm8, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm9, %xmm15
    mulsd %xmm9, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm10, %xmm15
    mulsd %xmm10, %xmm15
    addsd %xmm15, %xmm14
    mulsd .Lhalf(%rip), %xmm14
    mulsd %xmm7, %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm14, -464(%rbp)  # ER

    # UL, UR, FL, FR components
    # UL0 = rhoL, UL1 = rhoL*uL, UL4 = EL
    # UR0 = rhoR, UR1 = rhoR*uR, UR4 = ER
    # FL0 = rhoL*uL, FL1 = rhoL*uL^2+pL, FL2 = rhoL*uL*vL, FL3 = rhoL*uL*wL, FL4 = (EL+pL)*uL
    # FR0 = rhoR*uR, etc.

    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14      # FL0
    movsd %xmm14, -472(%rbp)
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    mulsd %xmm1, %xmm14
    addsd %xmm4, %xmm14      # FL1
    movsd %xmm14, -480(%rbp)
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    mulsd %xmm2, %xmm14      # FL2
    movsd %xmm14, -488(%rbp)
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    mulsd %xmm3, %xmm14      # FL3
    movsd %xmm14, -496(%rbp)
    movsd -456(%rbp), %xmm14
    addsd %xmm4, %xmm14
    mulsd %xmm1, %xmm14      # FL4
    movsd %xmm14, -504(%rbp)

    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14      # FR0
    movsd %xmm14, -512(%rbp)
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    mulsd %xmm8, %xmm14
    addsd %xmm11, %xmm14     # FR1
    movsd %xmm14, -520(%rbp)
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    mulsd %xmm9, %xmm14      # FR2
    movsd %xmm14, -528(%rbp)
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    mulsd %xmm10, %xmm14     # FR3
    movsd %xmm14, -536(%rbp)
    movsd -464(%rbp), %xmm14
    addsd %xmm11, %xmm14
    mulsd %xmm8, %xmm14      # FR4
    movsd %xmm14, -544(%rbp)

    # Hybrid check
    cmpl $0, -32(%rbp)
    je .Lnon_hybrid
    cmpl $0, -396(%rbp)
    je .Lnon_hybrid

    # Hybrid flux
    movsd -440(%rbp), %xmm14
    xorpd %xmm15, %xmm15
    ucomisd %xmm15, %xmm14
    ja .Lhybrid_use_FL
    movsd -448(%rbp), %xmm14
    ucomisd %xmm15, %xmm14
    jb .Lhybrid_use_FR
    # S_L<=0 and S_R>=0: use combined
    movsd -448(%rbp), %xmm14
    subsd -440(%rbp), %xmm14
    movsd %xmm14, -552(%rbp)  # denom
    # component 0
    movsd -448(%rbp), %xmm14
    mulsd -472(%rbp), %xmm14
    movsd -440(%rbp), %xmm15
    mulsd -512(%rbp), %xmm15
    subsd %xmm15, %xmm14
    movsd %xmm7, %xmm15
    subsd %xmm0, %xmm15
    movsd -448(%rbp), %xmm0
    mulsd -440(%rbp), %xmm0
    mulsd %xmm0, %xmm15
    addsd %xmm15, %xmm14
    divsd -552(%rbp), %xmm14
    movsd %xmm14, -560(%rbp)
    # component 1
    movsd -448(%rbp), %xmm14
    mulsd -480(%rbp), %xmm14
    movsd -440(%rbp), %xmm15
    mulsd -520(%rbp), %xmm15
    subsd %xmm15, %xmm14
    movsd %xmm7, %xmm15
    mulsd %xmm8, %xmm15
    movsd %xmm0, %xmm0       # rhoL
    mulsd %xmm1, %xmm0
    subsd %xmm0, %xmm15
    movsd -448(%rbp), %xmm0
    mulsd -440(%rbp), %xmm0
    mulsd %xmm0, %xmm15
    addsd %xmm15, %xmm14
    divsd -552(%rbp), %xmm14
    movsd %xmm14, -568(%rbp)
    # ... (similarly for other components)
    # For brevity, we'll copy the pattern
    # Comp 2
    movsd -448(%rbp), %xmm14
    mulsd -488(%rbp), %xmm14
    movsd -440(%rbp), %xmm15
    mulsd -528(%rbp), %xmm15
    subsd %xmm15, %xmm14
    movsd %xmm7, %xmm15
    mulsd %xmm9, %xmm15
    movsd %xmm0, %xmm0
    mulsd %xmm2, %xmm0
    subsd %xmm0, %xmm15
    movsd -448(%rbp), %xmm0
    mulsd -440(%rbp), %xmm0
    mulsd %xmm0, %xmm15
    addsd %xmm15, %xmm14
    divsd -552(%rbp), %xmm14
    movsd %xmm14, -576(%rbp)
    # Comp 3
    movsd -448(%rbp), %xmm14
    mulsd -496(%rbp), %xmm14
    movsd -440(%rbp), %xmm15
    mulsd -536(%rbp), %xmm15
    subsd %xmm15, %xmm14
    movsd %xmm7, %xmm15
    mulsd %xmm10, %xmm15
    movsd %xmm0, %xmm0
    mulsd %xmm3, %xmm0
    subsd %xmm0, %xmm15
    movsd -448(%rbp), %xmm0
    mulsd -440(%rbp), %xmm0
    mulsd %xmm0, %xmm15
    addsd %xmm15, %xmm14
    divsd -552(%rbp), %xmm14
    movsd %xmm14, -584(%rbp)
    # Comp 4
    movsd -448(%rbp), %xmm14
    mulsd -504(%rbp), %xmm14
    movsd -440(%rbp), %xmm15
    mulsd -544(%rbp), %xmm15
    subsd %xmm15, %xmm14
    movsd -464(%rbp), %xmm15
    subsd -456(%rbp), %xmm15
    movsd -448(%rbp), %xmm0
    mulsd -440(%rbp), %xmm0
    mulsd %xmm0, %xmm15
    addsd %xmm15, %xmm14
    divsd -552(%rbp), %xmm14
    movsd %xmm14, -592(%rbp)
    # Assemble F
    movsd -560(%rbp), %xmm0
    movsd -568(%rbp), %xmm1
    movsd -576(%rbp), %xmm2
    movsd -584(%rbp), %xmm3
    movsd -592(%rbp), %xmm4
    jmp .Lafter_riemann

.Lhybrid_use_FL:
    movsd -472(%rbp), %xmm0
    movsd -480(%rbp), %xmm1
    movsd -488(%rbp), %xmm2
    movsd -496(%rbp), %xmm3
    movsd -504(%rbp), %xmm4
    jmp .Lafter_riemann

.Lhybrid_use_FR:
    movsd -512(%rbp), %xmm0
    movsd -520(%rbp), %xmm1
    movsd -528(%rbp), %xmm2
    movsd -536(%rbp), %xmm3
    movsd -544(%rbp), %xmm4
    jmp .Lafter_riemann

.Lnon_hybrid:
    # Standard Riemann
    # q* = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL))
    movsd -448(%rbp), %xmm14
    subsd %xmm8, %xmm14      # SR-uR
    movsd %xmm7, %xmm15
    mulsd %xmm8, %xmm15
    mulsd %xmm14, %xmm15
    movsd %xmm15, -600(%rbp)
    movsd -440(%rbp), %xmm15
    subsd %xmm1, %xmm15      # SL-uL
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    mulsd %xmm15, %xmm14
    subsd %xmm14, -600(%rbp)
    movsd -600(%rbp), %xmm15
    addsd %xmm4, %xmm15
    subsd %xmm11, %xmm15
    # denom
    movsd %xmm7, %xmm14
    mulsd %xmm14, %xmm14     # unused? Actually compute properly
    movsd %xmm7, %xmm14
    mulsd %xmm14, %xmm14     # rhoR * rhoR? No
    # We'll store q* in -600
    movsd -448(%rbp), %xmm14
    subsd %xmm8, %xmm14      # SR-uR
    movsd %xmm7, %xmm15
    mulsd %xmm14, %xmm15     # rhoR*(SR-uR)
    movsd -440(%rbp), %xmm14
    subsd %xmm1, %xmm14      # SL-uL
    movsd %xmm0, %xmm0
    mulsd %xmm14, %xmm0      # rhoL*(SL-uL)
    subsd %xmm0, %xmm15      # denom
    movsd %xmm15, -608(%rbp)
    movsd -600(%rbp), %xmm15
    divsd -608(%rbp), %xmm15
    movsd %xmm15, -600(%rbp)  # q*

    # p* = rhoL*(SL-uL)*(q*-uL)+pL
    movsd -440(%rbp), %xmm14
    subsd %xmm1, %xmm14      # SL-uL
    movsd %xmm0, %xmm0       # rhoL
    mulsd %xmm14, %xmm0      # rhoL*(SL-uL)
    movsd -600(%rbp), %xmm15
    subsd %xmm1, %xmm15      # q*-uL
    mulsd %xmm0, %xmm15
    addsd %xmm4, %xmm15
    movsd %xmm15, -616(%rbp)  # p*

    # Compute U*_L and U*_R components
    # U*L0 = rhoL*(SL-uL)/(SL-q*)
    movsd -440(%rbp), %xmm14
    subsd %xmm1, %xmm14      # NL
    movsd %xmm0, %xmm15      # rhoL
    mulsd %xmm14, %xmm15     # rhoL*NL
    movsd -440(%rbp), %xmm14
    subsd -600(%rbp), %xmm14 # DL
    divsd %xmm14, %xmm15
    movsd %xmm15, -624(%rbp)
    # U*L1 = U*L0 * q*
    mulsd -600(%rbp), %xmm15
    movsd %xmm15, -632(%rbp)
    # U*L2 = rhoL*vL*NL/DL
    movsd %xmm0, %xmm15
    mulsd %xmm2, %xmm15
    mulsd %xmm14, %xmm15
    divsd %xmm14, %xmm15
    movsd %xmm15, -640(%rbp)
    # U*L3 = rhoL*wL*NL/DL
    movsd %xmm0, %xmm15
    mulsd %xmm3, %xmm15
    mulsd %xmm14, %xmm15
    divsd %xmm14, %xmm15
    movsd %xmm15, -648(%rbp)
    # U*L4 = (EL*NL + p* q* - pL*uL)/DL
    movsd -456(%rbp), %xmm15
    mulsd %xmm14, %xmm15
    movsd -616(%rbp), %xmm14
    mulsd -600(%rbp), %xmm14
    addsd %xmm14, %xmm15
    movsd %xmm4, %xmm14
    mulsd %xmm1, %xmm14
    subsd %xmm14, %xmm15
    movsd -440(%rbp), %xmm14
    subsd -600(%rbp), %xmm14
    divsd %xmm14, %xmm15
    movsd %xmm15, -656(%rbp)

    # U*R0 = rhoR*(SR-uR)/(SR-q*)
    movsd -448(%rbp), %xmm14
    subsd %xmm8, %xmm14      # NR
    movsd %xmm7, %xmm15
    mulsd %xmm14, %xmm15
    movsd -448(%rbp), %xmm14
    subsd -600(%rbp), %xmm14 # DR
    divsd %xmm14, %xmm15
    movsd %xmm15, -664(%rbp)
    # U*R1 = U*R0 * q*
    mulsd -600(%rbp), %xmm15
    movsd %xmm15, -672(%rbp)
    # U*R2 = rhoR*vR*NR/DR
    movsd %xmm7, %xmm15
    mulsd %xmm9, %xmm15
    mulsd %xmm14, %xmm15
    divsd %xmm14, %xmm15
    movsd %xmm15, -680(%rbp)
    # U*R3
    movsd %xmm7, %xmm15
    mulsd %xmm10, %xmm15
    mulsd %xmm14, %xmm15
    divsd %xmm14, %xmm15
    movsd %xmm15, -688(%rbp)
    # U*R4
    movsd -464(%rbp), %xmm15
    mulsd %xmm14, %xmm15
    movsd -616(%rbp), %xmm14
    mulsd -600(%rbp), %xmm14
    addsd %xmm14, %xmm15
    movsd %xmm11, %xmm14
    mulsd %xmm8, %xmm14
    subsd %xmm14, %xmm15
    movsd -448(%rbp), %xmm14
    subsd -600(%rbp), %xmm14
    divsd %xmm14, %xmm15
    movsd %xmm15, -696(%rbp)

    # Choose flux
    movsd -440(%rbp), %xmm14
    xorpd %xmm15, %xmm15
    ucomisd %xmm15, %xmm14
    jae .Luse_FL
    movsd -600(%rbp), %xmm14
    ucomisd %xmm15, %xmm14
    jae .Luse_starL
    movsd -448(%rbp), %xmm14
    ucomisd %xmm15, %xmm14
    jae .Luse_starR
    # else use FR
    movsd -512(%rbp), %xmm0
    movsd -520(%rbp), %xmm1
    movsd -528(%rbp), %xmm2
    movsd -536(%rbp), %xmm3
    movsd -544(%rbp), %xmm4
    jmp .Lafter_riemann

.Luse_FL:
    movsd -472(%rbp), %xmm0
    movsd -480(%rbp), %xmm1
    movsd -488(%rbp), %xmm2
    movsd -496(%rbp), %xmm3
    movsd -504(%rbp), %xmm4
    jmp .Lafter_riemann

.Luse_starL:
    movsd -472(%rbp), %xmm0
    movsd -440(%rbp), %xmm14
    movsd -624(%rbp), %xmm15
    subsd %xmm0, %xmm15
    mulsd %xmm14, %xmm15
    addsd %xmm15, %xmm0
    movsd %xmm0, -704(%rbp)
    movsd -480(%rbp), %xmm1
    movsd -440(%rbp), %xmm14
    movsd -632(%rbp), %xmm15
    movsd %xmm0, %xmm0
    mulsd %xmm1, %xmm0
    subsd %xmm0, %xmm15
    mulsd %xmm14, %xmm15
    addsd %xmm15, %xmm1
    movsd -488(%rbp), %xmm2
    movsd -440(%rbp), %xmm14
    movsd -640(%rbp), %xmm15
    movsd %xmm0, %xmm0
    mulsd %xmm2, %xmm0
    subsd %xmm0, %xmm15
    mulsd %xmm14, %xmm15
    addsd %xmm15, %xmm2
    movsd -496(%rbp), %xmm3
    movsd -440(%rbp), %xmm14
    movsd -648(%rbp), %xmm15
    movsd %xmm0, %xmm0
    mulsd %xmm3, %xmm0
    subsd %xmm0, %xmm15
    mulsd %xmm14, %xmm15
    addsd %xmm15, %xmm3
    movsd -504(%rbp), %xmm4
    movsd -440(%rbp), %xmm14
    movsd -656(%rbp), %xmm15
    movsd -456(%rbp), %xmm0
    subsd %xmm0, %xmm15
    mulsd %xmm14, %xmm15
    addsd %xmm15, %xmm4
    movsd -704(%rbp), %xmm0
    jmp .Lafter_riemann

.Luse_starR:
    movsd -512(%rbp), %xmm0
    movsd -448(%rbp), %xmm14
    movsd -664(%rbp), %xmm15
    movsd %xmm7, %xmm0
    subsd %xmm0, %xmm15
    mulsd %xmm14, %xmm15
    addsd %xmm15, %xmm0
    movsd %xmm0, -704(%rbp)
    movsd -520(%rbp), %xmm1
    movsd -448(%rbp), %xmm14
    movsd -672(%rbp), %xmm15
    movsd %xmm7, %xmm0
    mulsd %xmm8, %xmm0
    subsd %xmm0, %xmm15
    mulsd %xmm14, %xmm15
    addsd %xmm15, %xmm1
    movsd -528(%rbp), %xmm2
    movsd -448(%rbp), %xmm14
    movsd -680(%rbp), %xmm15
    movsd %xmm7, %xmm0
    mulsd %xmm9, %xmm0
    subsd %xmm0, %xmm15
    mulsd %xmm14, %xmm15
    addsd %xmm15, %xmm2
    movsd -536(%rbp), %xmm3
    movsd -448(%rbp), %xmm14
    movsd -688(%rbp), %xmm15
    movsd %xmm7, %xmm0
    mulsd %xmm10, %xmm0
    subsd %xmm0, %xmm15
    mulsd %xmm14, %xmm15
    addsd %xmm15, %xmm3
    movsd -544(%rbp), %xmm4
    movsd -448(%rbp), %xmm14
    movsd -696(%rbp), %xmm15
    movsd -464(%rbp), %xmm0
    subsd %xmm0, %xmm15
    mulsd %xmm14, %xmm15
    addsd %xmm15, %xmm4
    movsd -704(%rbp), %xmm0
    jmp .Lafter_riemann

.Lzero_flux:
    xorpd %xmm0, %xmm0
    xorpd %xmm1, %xmm1
    xorpd %xmm2, %xmm2
    xorpd %xmm3, %xmm3
    xorpd %xmm4, %xmm4

.Lafter_riemann:
    # Artificial viscosity
    # Use original rhoL, uL, vL, wL, rhoR, uR, vR, wR, EL, ER
    movsd -288(%rbp), %xmm5  # rhoL
    movsd -296(%rbp), %xmm6  # uL
    movsd -304(%rbp), %xmm7  # vL
    movsd -312(%rbp), %xmm8  # wL
    movsd -344(%rbp), %xmm9  # rhoR
    movsd -352(%rbp), %xmm10 # uR
    movsd -360(%rbp), %xmm11 # vR
    movsd -368(%rbp), %xmm12 # wR
    movsd -456(%rbp), %xmm13 # EL
    movsd -464(%rbp), %xmm14 # ER

    movsd -64(%rbp), %xmm15   # cvisc
    movsd %xmm6, %xmm0
    subsd %xmm10, %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0       # nu

    # F += nu*(W_A - W_B)
    # W_A[0]=rhoL, W_B[0]=rhoR
    movsd %xmm5, %xmm1
    subsd %xmm9, %xmm1
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm0? Wait, we need to add to F. So we'll add to F components.

    movsd %xmm5, %xmm1
    subsd %xmm9, %xmm1
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm0       # F0 += nu*(rhoL-rhoR)

    movsd %xmm5, %xmm1
    mulsd %xmm6, %xmm1
    movsd %xmm9, %xmm2
    mulsd %xmm10, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm1? Actually we need to add to F1. But %xmm0 already holds nu. Let's use temp.

    # We'll recompute nu into a temp and then add
    movsd -64(%rbp), %xmm15
    movsd %xmm6, %xmm0
    subsd %xmm10, %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0      # nu

    # F0 += nu*(rhoL-rhoR)
    movsd %xmm5, %xmm1
    subsd %xmm9, %xmm1
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm0? No, F0 is in %xmm0? Not anymore.

    # We'll use a separate register for F0-F4 then store
    # Actually we have F in %xmm0-%xmm4 from above. Use temps.

    movsd %xmm0, %xmm15      # save nu
    # F0
    movsd %xmm0, %xmm1       # nu
    movsd %xmm5, %xmm2
    subsd %xmm9, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    # F1
    movsd %xmm0, %xmm1
    movsd %xmm5, %xmm2
    mulsd %xmm6, %xmm2
    movsd %xmm9, %xmm3
    mulsd %xmm10, %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm1
    # F2
    movsd %xmm0, %xmm2
    movsd %xmm5, %xmm3
    mulsd %xmm7, %xmm3
    movsd %xmm9, %xmm4
    mulsd %xmm11, %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm2
    # F3
    movsd %xmm0, %xmm3
    movsd %xmm5, %xmm4
    mulsd %xmm8, %xmm4
    movsd %xmm9, %xmm10
    mulsd %xmm12, %xmm10
    subsd %xmm10, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm3
    # F4
    movsd %xmm0, %xmm4
    movsd %xmm13, %xmm10
    subsd %xmm14, %xmm10
    mulsd %xmm4, %xmm10
    addsd %xmm10, %xmm4

    # Store flux
    movq -72(%rbp), %rdi
    movq %r14, %rax
    imulq $5, %rax
    movsd %xmm0, (%rdi,%rax,8)
    movsd %xmm1, 8(%rdi,%rax,8)
    movsd %xmm2, 16(%rdi,%rax,8)
    movsd %xmm3, 24(%rdi,%rax,8)
    movsd %xmm4, 32(%rdi,%rax,8)

    incq %r14
    jmp .Lface_loop

.Lface_done:
    movq %rbp, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

# Helper to compute f~ for a given j (in %rax)
# Uses %xmm0 for result, modifies %xmm0-%xmm5
compute_ft:
    # load cells j-2, j-1, j, j+1, j+2 for pressure and gamma
    movq -16(%rbp), %rsi
    movq %rax, %rcx
    # indices: cell = j+4 in array, then *7 + 4 for pressure, +5 for gamma, +1 for u
    # Compute offsets
    leaq -2(%rax), %rdx
    addq $4, %rdx
    imulq $7, %rdx
    addq $4, %rdx
    movsd (%rsi,%rdx,8), %xmm1   # p_{j-2}
    leaq -1(%rax), %rdx
    addq $4, %rdx
    imulq $7, %rdx
    addq $4, %rdx
    movsd (%rsi,%rdx,8), %xmm2   # p_{j-1}
    leaq 0(%rax), %rdx
    addq $4, %rdx
    imulq $7, %rdx
    addq $4, %rdx
    movsd (%rsi,%rdx,8), %xmm3   # p_j
    leaq 1(%rax), %rdx
    addq $4, %rdx
    imulq $7, %rdx
    addq $4, %rdx
    movsd (%rsi,%rdx,8), %xmm4   # p_{j+1}
    leaq 2(%rax), %rdx
    addq $4, %rdx
    imulq $7, %rdx
    addq $4, %rdx
    movsd (%rsi,%rdx,8), %xmm5   # p_{j+2}
    leaq 0(%rax), %rdx
    addq $4, %rdx
    imulq $7, %rdx
    addq $5, %rdx
    movsd (%rsi,%rdx,8), %xmm0   # gamma_j
    # delta_p = |p_{j+1} - p_{j-1}|
    movsd %xmm4, %xmm6
    subsd %xmm2, %xmm6
    andpd .Labsmask(%rip), %xmm6
    # denom_b = max(eta, |p_{j+2}-p_{j-2}|)
    movsd %xmm5, %xmm7
    subsd %xmm1, %xmm7
    andpd .Labsmask(%rip), %xmm7
    movsd .Leta(%rip), %xmm8
    maxsd %xmm8, %xmm7
    # b = delta_p / denom_b
    movsd %xmm6, %xmm9
    divsd %xmm7, %xmm9
    # Z = delta_p / (gamma_j * p_j)
    mulsd %xmm0, %xmm3
    movsd %xmm6, %xmm10
    divsd %xmm3, %xmm10
    # a = max(0, min(1, (0.85 - b)/(0.85-0.75)))
    movsd .Lp85(%rip), %xmm11
    subsd %xmm9, %xmm11
    movsd .Lp10(%rip), %xmm12
    divsd %xmm12, %xmm11
    maxsd .Lzero(%rip), %xmm11
    minsd .Lone(%rip), %xmm11
    # check u_{j+1} < u_{j-1}
    leaq 1(%rax), %rdx
    addq $4, %rdx
    imulq $7, %rdx
    addq $1, %rdx
    movsd (%rsi,%rdx,8), %xmm13   # u_{j+1}
    leaq -1(%rax), %rdx
    addq $4, %rdx
    imulq $7, %rdx
    addq $1, %rdx
    movsd (%rsi,%rdx,8), %xmm14   # u_{j-1}
    ucomisd %xmm14, %xmm13
    jae .Lft_skip
    # ft = max(a, min(1, (0.75 - Z)/(0.75-0.25)))
    movsd .Lp75(%rip), %xmm15
    subsd %xmm10, %xmm15
    movsd .Lp50(%rip), %xmm16
    divsd %xmm16, %xmm15
    maxsd %xmm11, %xmm15
    minsd .Lone(%rip), %xmm15
    movsd %xmm15, %xmm0
    ret
.Lft_skip:
    movsd .Lone(%rip), %xmm0
    ret

.section .rodata
.align 8
.Lzero:    .double 0.0
.Lone:     .double 1.0
.Lonethird: .double 0.3333333333333333
.Ltwo:     .double 2.0
.Lthree:   .double 3.0
.Lfour:    .double 4.0
.Lfive6th: .double 0.8333333333333334
.Lseven6th:.double 1.1666666666666667
.Leleven6th:.double 1.8333333333333333
.Lone6th:  .double 0.16666666666666666
.Lthirteen12:.double 1.0833333333333333
.Lquarter: .double 0.25
.Lhalf:    .double 0.5
.Leps:     .double 1e-36
.Leta:     .double 1e-99
.Lp1:      .double 0.1
.Lp2:      .double 0.6
.Lp3:      .double 0.3
.Lp10:     .double 0.10
.Lp50:     .double 0.50
.Lp75:     .double 0.75
.Lp85:     .double 0.85
.Labsmask: .quad 0x7fffffffffffffff, 0
