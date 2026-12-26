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
    subq $448, %rsp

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

    # Allocate workspace: flatten (n+2)*8, Qplus (n+2)*56, Qminus (n+2)*56
    movq -8(%rbp), %rax
    addq $2, %rax
    movq %rax, -80(%rbp)     # n+2
    shlq $3, %rax
    movq %rax, -88(%rbp)     # flatten_bytes
    movq -80(%rbp), %rax
    imulq $56, %rax
    movq %rax, -96(%rbp)     # Q_bytes

    movq -88(%rbp), %rax
    movq -96(%rbp), %rcx
    leaq (%rax,%rcx,2), %rax
    subq %rax, %rsp
    movq %rsp, %rbx          # flatten base
    movq %rbx, -104(%rbp)
    addq -88(%rbp), %rbx
    movq %rbx, -112(%rbp)    # Qplus base
    addq -96(%rbp), %rbx
    movq %rbx, -120(%rbp)    # Qminus base

    # ---------- Flattening ----------
    movq -80(%rbp), %rax
    movq %rax, -128(%rbp)    # loop count n+2
    xorq %r14, %r14          # idx 0..n+1, represents C+1

.Lflatten_loop:
    cmp qword ptr -128(%rbp), %r14
    jge .Lflatten_done

    movq %r14, %r15
    subq $1, %r15            # C = idx-1

    # Compute f~ for j = C-1, C, C+1
    # j = C-1
    movq %r15, %rax
    subq $1, %rax
    call compute_ft
    movsd %xmm0, -136(%rbp)

    # j = C
    movq %r15, %rax
    call compute_ft
    movsd %xmm0, -144(%rbp)

    # j = C+1
    movq %r15, %rax
    addq $1, %rax
    call compute_ft
    movsd %xmm0, -152(%rbp)

    # f_C = min
    movsd -136(%rbp), %xmm0
    minsd -144(%rbp), %xmm0
    minsd -152(%rbp), %xmm0

    movq -104(%rbp), %rax
    movsd %xmm0, (%rax,%r14,8)

    incq %r14
    jmp .Lflatten_loop
.Lflatten_done:

    # ---------- Reconstruction ----------
    movq -80(%rbp), %rax
    movq %rax, -128(%rbp)
    xorq %r14, %r14          # idx 0..n+1, represents C+1

.Lrecon_loop:
    cmp qword ptr -128(%rbp), %r14
    jge .Lrecon_done

    movq %r14, %r15
    subq $1, %r15            # C

    # Load f_C
    movq -104(%rbp), %rax
    movsd (%rax,%r14,8), %xmm15

    # Loop over 7 variables
    xorl %ebx, %ebx
.Lvar_loop:
    cmpl $7, %ebx
    jge .Lvar_done

    movq -16(%rbp), %rsi

    # Load q_{-2}..q_2 for variable ebx
    # cell index = C+k + 4, then *7 + var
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

    # Store for later
    movsd %xmm0, -160(%rbp)
    movsd %xmm1, -168(%rbp)
    movsd %xmm2, -176(%rbp)
    movsd %xmm3, -184(%rbp)
    movsd %xmm4, -192(%rbp)

    # P1 = 1/3 qm2 - 7/6 qm1 + 11/6 q0
    movsd .Lonethird(%rip), %xmm5
    mulsd %xmm0, %xmm5
    movsd .Lseven6th(%rip), %xmm6
    mulsd %xmm1, %xmm6
    subsd %xmm6, %xmm5
    movsd .Leleven6th(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -200(%rbp)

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
    movsd %xmm5, -208(%rbp)

    # P3 = 1/3 q0 + 5/6 q1 - 1/6 q2
    movsd .Lonethird(%rip), %xmm5
    mulsd %xmm2, %xmm5
    movsd .Lfive6th(%rip), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    movsd .Lone6th(%rip), %xmm6
    mulsd %xmm4, %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm5, -216(%rbp)

    # M1 = -1/6 qm2 + 5/6 qm1 + 1/3 q0
    movsd -160(%rbp), %xmm5
    movsd .Lone6th(%rip), %xmm6
    mulsd %xmm5, %xmm6
    xorpd %xmm5, %xmm5
    subsd %xmm6, %xmm5
    movsd -168(%rbp), %xmm0
    movsd .Lfive6th(%rip), %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm6, %xmm5
    movsd -176(%rbp), %xmm0
    movsd .Lonethird(%rip), %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -224(%rbp)

    # M2 = 1/3 qm1 + 5/6 q0 - 1/6 q1
    movsd -168(%rbp), %xmm5
    movsd .Lonethird(%rip), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, %xmm5
    movsd -176(%rbp), %xmm0
    movsd .Lfive6th(%rip), %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm6, %xmm5
    movsd -184(%rbp), %xmm0
    movsd .Lone6th(%rip), %xmm6
    mulsd %xmm0, %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm5, -232(%rbp)

    # M3 = 11/6 q0 - 7/6 q1 + 1/3 q2
    movsd -176(%rbp), %xmm5
    movsd .Leleven6th(%rip), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, %xmm5
    movsd -184(%rbp), %xmm0
    movsd .Lseven6th(%rip), %xmm6
    mulsd %xmm0, %xmm6
    subsd %xmm6, %xmm5
    movsd -192(%rbp), %xmm0
    movsd .Lonethird(%rip), %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -240(%rbp)

    # Reload q
    movsd -160(%rbp), %xmm0
    movsd -168(%rbp), %xmm1
    movsd -176(%rbp), %xmm2
    movsd -184(%rbp), %xmm3
    movsd -192(%rbp), %xmm4

    # beta1 = 13/12 (qm2-2qm1+q0)^2 + 1/4 (qm2-4qm1+3q0)^2
    movsd .Ltwo(%rip), %xmm5
    mulsd %xmm1, %xmm5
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
    movsd %xmm6, -248(%rbp)

    # beta2 = 13/12 (qm1-2q0+q1)^2 + 1/4 (qm1-q1)^2
    movsd .Ltwo(%rip), %xmm5
    mulsd %xmm2, %xmm5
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
    movsd %xmm6, -256(%rbp)

    # beta3 = 13/12 (q0-2q1+q2)^2 + 1/4 (3q0-4q1+q2)^2
    movsd .Ltwo(%rip), %xmm5
    mulsd %xmm3, %xmm5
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
    movsd %xmm5, -264(%rbp)

    # tau5 = |beta1 - beta3|
    movsd -248(%rbp), %xmm5
    subsd -264(%rbp), %xmm5
    andpd .Labsmask(%rip), %xmm5
    movsd %xmm5, -272(%rbp)

    # Plus weights
    movsd -248(%rbp), %xmm0
    addsd .Leps(%rip), %xmm0
    movsd -272(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    mulsd .Lp1(%rip), %xmm1
    movsd %xmm1, -280(%rbp)

    movsd -256(%rbp), %xmm0
    addsd .Leps(%rip), %xmm0
    movsd -272(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    mulsd .Lp2(%rip), %xmm1
    movsd %xmm1, -288(%rbp)

    movsd -264(%rbp), %xmm0
    addsd .Leps(%rip), %xmm0
    movsd -272(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    mulsd .Lp3(%rip), %xmm1
    movsd %xmm1, -296(%rbp)

    # sum and normalize plus
    movsd -280(%rbp), %xmm0
    addsd -288(%rbp), %xmm0
    addsd -296(%rbp), %xmm0
    movsd -280(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -280(%rbp)
    movsd -288(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -288(%rbp)
    movsd -296(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -296(%rbp)

    # qplus = f*(sum) + (1-f)*q0
    movsd -200(%rbp), %xmm0
    mulsd -280(%rbp), %xmm0
    movsd -208(%rbp), %xmm1
    mulsd -288(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -216(%rbp), %xmm1
    mulsd -296(%rbp), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    movsd .Lone(%rip), %xmm1
    subsd %xmm15, %xmm1
    mulsd -176(%rbp), %xmm1
    addsd %xmm1, %xmm0

    movq -112(%rbp), %rax
    movq %r14, %rcx
    imulq $7, %rcx
    addq %rbx, %rcx
    movsd %xmm0, (%rax,%rcx,8)

    # Minus weights
    movsd -248(%rbp), %xmm0
    addsd .Leps(%rip), %xmm0
    movsd -272(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    mulsd .Lp3(%rip), %xmm1
    movsd %xmm1, -304(%rbp)

    movsd -256(%rbp), %xmm0
    addsd .Leps(%rip), %xmm0
    movsd -272(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    mulsd .Lp2(%rip), %xmm1
    movsd %xmm1, -312(%rbp)

    movsd -264(%rbp), %xmm0
    addsd .Leps(%rip), %xmm0
    movsd -272(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    mulsd .Lp1(%rip), %xmm1
    movsd %xmm1, -320(%rbp)

    movsd -304(%rbp), %xmm0
    addsd -312(%rbp), %xmm0
    addsd -320(%rbp), %xmm0
    movsd -304(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -304(%rbp)
    movsd -312(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -312(%rbp)
    movsd -320(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -320(%rbp)

    # qminus = f*(sum) + (1-f)*q0
    movsd -224(%rbp), %xmm0
    mulsd -304(%rbp), %xmm0
    movsd -232(%rbp), %xmm1
    mulsd -312(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -240(%rbp), %xmm1
    mulsd -320(%rbp), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    movsd .Lone(%rip), %xmm1
    subsd %xmm15, %xmm1
    mulsd -176(%rbp), %xmm1
    addsd %xmm1, %xmm0

    movq -120(%rbp), %rax
    movq %r14, %rcx
    imulq $7, %rcx
    addq %rbx, %rcx
    movsd %xmm0, (%rax,%rcx,8)

    incq %rbx
    jmp .Lvar_loop
.Lvar_done:

    # Check (q+ - q0)*(q0 - q-) <= 0
    movq -112(%rbp), %rax
    movq %r14, %rcx
    imulq $7, %rcx
    addq %rbx, %rcx
    movsd (%rax,%rcx,8), %xmm0   # qplus for last variable? No, we need to check per variable.

    # Actually we need to check per variable. We'll redo for each variable (simpler).
    # For each var, load qplus, q0, qminus and check.

    xorq %r13, %r13
.Lcheck_var:
    cmpq $7, %r13
    jge .Lcheck_done

    movq -112(%rbp), %rax
    movq %r14, %rcx
    imulq $7, %rcx
    addq %r13, %rcx
    movsd (%rax,%rcx,8), %xmm0   # qplus

    movq -120(%rbp), %rax
    movq %r14, %rcx
    imulq $7, %rcx
    addq %r13, %rcx
    movsd (%rax,%rcx,8), %xmm1   # qminus

    movq -16(%rbp), %rax
    movq %r15, %rcx
    addq $4, %rcx
    imulq $7, %rcx
    addq %r13, %rcx
    movsd (%rax,%rcx,8), %xmm2   # q0

    movsd %xmm0, %xmm3
    subsd %xmm2, %xmm3
    movsd %xmm2, %xmm4
    subsd %xmm1, %xmm4
    mulsd %xmm3, %xmm4
    xorpd %xmm5, %xmm5
    ucomisd %xmm5, %xmm4
    ja .Lcheck_next

    # set both to q0
    movq -112(%rbp), %rax
    movq %r14, %rcx
    imulq $7, %rcx
    addq %r13, %rcx
    movsd %xmm2, (%rax,%rcx,8)
    movq -120(%rbp), %rax
    movq %r14, %rcx
    imulq $7, %rcx
    addq %r13, %rcx
    movsd %xmm2, (%rax,%rcx,8)

.Lcheck_next:
    incq %r13
    jmp .Lcheck_var
.Lcheck_done:

    incq %r14
    jmp .Lrecon_loop
.Lrecon_done:

    # ---------- Face loop ----------
    xorq %r14, %r14          # f = 0
.Lface_loop:
    movq -8(%rbp), %rax
    cmpq %rax, %r14
    jge .Lface_done

    # A = f-1, B = f
    movq %r14, %r15
    subq $1, %r15            # A

    # Load V_L from Qplus[A+1] (since Qplus index = cell+1)
    movq %r15, %rax
    addq $1, %rax
    imulq $7, %rax
    movq -112(%rbp), %rcx
    leaq (%rcx,%rax,8), %rdx
    movsd (%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd 16(%rdx), %xmm2
    movsd 24(%rdx), %xmm3
    movsd 32(%rdx), %xmm4
    movsd 40(%rdx), %xmm5
    movsd 48(%rdx), %xmm6

    # Load V_R from Qminus[B+1]
    movq %r14, %rax
    addq $1, %rax
    imulq $7, %rax
    movq -120(%rbp), %rcx
    leaq (%rcx,%rax,8), %rsi
    movsd (%rsi), %xmm7
    movsd 8(%rsi), %xmm8
    movsd 16(%rsi), %xmm9
    movsd 24(%rsi), %xmm10
    movsd 32(%rsi), %xmm11
    movsd 40(%rsi), %xmm12
    movsd 48(%rsi), %xmm13

    # Clamp density and pressure
    movsd -48(%rbp), %xmm14
    maxsd %xmm14, %xmm0
    maxsd %xmm14, %xmm7
    movsd -56(%rbp), %xmm14
    maxsd %xmm14, %xmm4
    maxsd %xmm14, %xmm11

    # Save original for viscosity
    movsd %xmm0, -328(%rbp)  # rhoL
    movsd %xmm1, -336(%rbp)  # uL
    movsd %xmm2, -344(%rbp)  # vL
    movsd %xmm3, -352(%rbp)  # wL
    movsd %xmm7, -360(%rbp)  # rhoR
    movsd %xmm8, -368(%rbp)  # uR
    movsd %xmm9, -376(%rbp)  # vR
    movsd %xmm10, -384(%rbp) # wR

    # H = shock[A+1] || shock[B+1]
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
    movl %ecx, -392(%rbp)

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

    # Compute aL2 = gammaL*pL/rhoL
    movsd %xmm5, %xmm14
    mulsd %xmm4, %xmm14
    divsd %xmm0, %xmm14
    movsd %xmm14, -400(%rbp)
    # aR2
    movsd %xmm12, %xmm14
    mulsd %xmm11, %xmm14
    divsd %xmm7, %xmm14
    movsd %xmm14, -408(%rbp)

    # cL, cR
    movsd -400(%rbp), %xmm14
    sqrtsd %xmm14, %xmm14
    movsd %xmm14, -416(%rbp)
    movsd -408(%rbp), %xmm14
    sqrtsd %xmm14, %xmm14
    movsd %xmm14, -424(%rbp)

    # SL = min(uL-cL, uR-cR)
    movsd %xmm1, %xmm14
    subsd -416(%rbp), %xmm14
    movsd %xmm8, %xmm15
    subsd -424(%rbp), %xmm15
    minsd %xmm15, %xmm14
    movsd %xmm14, -432(%rbp)

    # SR = max(uL+cL, uR+cR)
    movsd %xmm1, %xmm14
    addsd -416(%rbp), %xmm14
    movsd %xmm8, %xmm15
    addsd -424(%rbp), %xmm15
    maxsd %xmm15, %xmm14
    movsd %xmm14, -440(%rbp)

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
    movsd %xmm14, -448(%rbp)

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
    movsd %xmm14, -456(%rbp)

    # FL components
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, -464(%rbp)  # FL0
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    mulsd %xmm1, %xmm14
    addsd %xmm4, %xmm14
    movsd %xmm14, -472(%rbp)  # FL1
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    mulsd %xmm2, %xmm14
    movsd %xmm14, -480(%rbp)  # FL2
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    mulsd %xmm3, %xmm14
    movsd %xmm14, -488(%rbp)  # FL3
    movsd -448(%rbp), %xmm14
    addsd %xmm4, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, -496(%rbp)  # FL4

    # FR components
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm14, -504(%rbp)  # FR0
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    mulsd %xmm8, %xmm14
    addsd %xmm11, %xmm14
    movsd %xmm14, -512(%rbp)  # FR1
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    mulsd %xmm9, %xmm14
    movsd %xmm14, -520(%rbp)  # FR2
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    mulsd %xmm10, %xmm14
    movsd %xmm14, -528(%rbp)  # FR3
    movsd -456(%rbp), %xmm14
    addsd %xmm11, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm14, -536(%rbp)  # FR4

    # Check hybrid
    cmpl $0, -32(%rbp)
    je .Lnon_hybrid
    cmpl $0, -392(%rbp)
    je .Lnon_hybrid

    # Hybrid branch
    movsd -432(%rbp), %xmm14
    xorpd %xmm15, %xmm15
    ucomisd %xmm15, %xmm14
    ja .Lhybrid_use_FL
    movsd -440(%rbp), %xmm14
    ucomisd %xmm15, %xmm14
    jb .Lhybrid_use_FR

    # S_L<=0, S_R>=0: combined
    movsd -440(%rbp), %xmm14
    subsd -432(%rbp), %xmm14
    movsd %xmm14, -544(%rbp)  # denom

    # comp 0
    movsd -464(%rbp), %xmm0
    movsd -440(%rbp), %xmm14
    mulsd %xmm0, %xmm14
    movsd -432(%rbp), %xmm15
    mulsd -504(%rbp), %xmm15
    subsd %xmm15, %xmm14
    movsd %xmm7, %xmm15
    subsd %xmm0, %xmm15
    movsd -440(%rbp), %xmm0
    mulsd -432(%rbp), %xmm0
    mulsd %xmm0, %xmm15
    addsd %xmm15, %xmm14
    divsd -544(%rbp), %xmm14
    movsd %xmm14, -544(%rbp)  # reuse as temp
    movsd %xmm14, -560(%rbp)

    # comp 1
    movsd -472(%rbp), %xmm0
    movsd -440(%rbp), %xmm14
    mulsd %xmm0, %xmm14
    movsd -432(%rbp), %xmm15
    mulsd -512(%rbp), %xmm15
    subsd %xmm15, %xmm14
    movsd %xmm7, %xmm15
    mulsd %xmm8, %xmm15
    movsd -328(%rbp), %xmm0
    mulsd -336(%rbp), %xmm0
    subsd %xmm0, %xmm15
    movsd -440(%rbp), %xmm0
    mulsd -432(%rbp), %xmm0
    mulsd %xmm0, %xmm15
    addsd %xmm15, %xmm14
    divsd -544(%rbp), %xmm14
    movsd %xmm14, -568(%rbp)

    # comp 2
    movsd -480(%rbp), %xmm0
    movsd -440(%rbp), %xmm14
    mulsd %xmm0, %xmm14
    movsd -432(%rbp), %xmm15
    mulsd -520(%rbp), %xmm15
    subsd %xmm15, %xmm14
    movsd %xmm7, %xmm15
    mulsd %xmm9, %xmm15
    movsd -328(%rbp), %xmm0
    mulsd -344(%rbp), %xmm0
    subsd %xmm0, %xmm15
    movsd -440(%rbp), %xmm0
    mulsd -432(%rbp), %xmm0
    mulsd %xmm0, %xmm15
    addsd %xmm15, %xmm14
    divsd -544(%rbp), %xmm14
    movsd %xmm14, -576(%rbp)

    # comp 3
    movsd -488(%rbp), %xmm0
    movsd -440(%rbp), %xmm14
    mulsd %xmm0, %xmm14
    movsd -432(%rbp), %xmm15
    mulsd -528(%rbp), %xmm15
    subsd %xmm15, %xmm14
    movsd %xmm7, %xmm15
    mulsd %xmm10, %xmm15
    movsd -328(%rbp), %xmm0
    mulsd -352(%rbp), %xmm0
    subsd %xmm0, %xmm15
    movsd -440(%rbp), %xmm0
    mulsd -432(%rbp), %xmm0
    mulsd %xmm0, %xmm15
    addsd %xmm15, %xmm14
    divsd -544(%rbp), %xmm14
    movsd %xmm14, -584(%rbp)

    # comp 4
    movsd -496(%rbp), %xmm0
    movsd -440(%rbp), %xmm14
    mulsd %xmm0, %xmm14
    movsd -432(%rbp), %xmm15
    mulsd -536(%rbp), %xmm15
    subsd %xmm15, %xmm14
    movsd -456(%rbp), %xmm15
    subsd -448(%rbp), %xmm15
    movsd -440(%rbp), %xmm0
    mulsd -432(%rbp), %xmm0
    mulsd %xmm0, %xmm15
    addsd %xmm15, %xmm14
    divsd -544(%rbp), %xmm14
    movsd %xmm14, -592(%rbp)

    movsd -560(%rbp), %xmm0
    movsd -568(%rbp), %xmm1
    movsd -576(%rbp), %xmm2
    movsd -584(%rbp), %xmm3
    movsd -592(%rbp), %xmm4
    jmp .Lafter_riemann

.Lhybrid_use_FL:
    movsd -464(%rbp), %xmm0
    movsd -472(%rbp), %xmm1
    movsd -480(%rbp), %xmm2
    movsd -488(%rbp), %xmm3
    movsd -496(%rbp), %xmm4
    jmp .Lafter_riemann

.Lhybrid_use_FR:
    movsd -504(%rbp), %xmm0
    movsd -512(%rbp), %xmm1
    movsd -520(%rbp), %xmm2
    movsd -528(%rbp), %xmm3
    movsd -536(%rbp), %xmm4
    jmp .Lafter_riemann

.Lnon_hybrid:
    # Compute q*
    # num = rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR
    movsd -440(%rbp), %xmm14
    subsd %xmm8, %xmm14      # SR-uR
    movsd %xmm7, %xmm15
    mulsd %xmm8, %xmm15
    mulsd %xmm14, %xmm15
    movsd %xmm15, -600(%rbp)

    movsd -432(%rbp), %xmm14
    subsd %xmm1, %xmm14      # SL-uL
    movsd %xmm0, %xmm15
    mulsd %xmm1, %xmm15
    mulsd %xmm14, %xmm15
    movsd -600(%rbp), %xmm0
    subsd %xmm15, %xmm0
    movsd -600(%rbp), %xmm0
    addsd %xmm4, %xmm0
    subsd %xmm11, %xmm0
    movsd %xmm0, -600(%rbp)

    # denom
    movsd -440(%rbp), %xmm14
    subsd %xmm8, %xmm14
    movsd %xmm7, %xmm15
    mulsd %xmm14, %xmm15
    movsd -432(%rbp), %xmm14
    subsd %xmm1, %xmm14
    movsd %xmm0, %xmm0
    mulsd %xmm14, %xmm0
    subsd %xmm0, %xmm15
    movsd %xmm15, -608(%rbp)

    movsd -600(%rbp), %xmm0
    divsd -608(%rbp), %xmm0
    movsd %xmm0, -600(%rbp)  # q*

    # p* = rhoL*(SL-uL)*(q*-uL)+pL
    movsd -432(%rbp), %xmm14
    subsd %xmm1, %xmm14
    movsd %xmm0, %xmm15
    mulsd %xmm14, %xmm15
    movsd -600(%rbp), %xmm14
    subsd %xmm1, %xmm14
    mulsd %xmm15, %xmm14
    addsd %xmm4, %xmm14
    movsd %xmm14, -616(%rbp)

    # Compute U*_L
    # NL = SL-uL, DL = SL-q*
    movsd -432(%rbp), %xmm14
    subsd %xmm1, %xmm14      # NL
    movsd %xmm0, %xmm15
    mulsd %xmm14, %xmm15     # rhoL*NL
    movsd -432(%rbp), %xmm14
    subsd -600(%rbp), %xmm14 # DL
    divsd %xmm14, %xmm15
    movsd %xmm15, -624(%rbp)  # U*L0

    mulsd -600(%rbp), %xmm15
    movsd %xmm15, -632(%rbp)  # U*L1

    movsd %xmm0, %xmm15
    mulsd %xmm2, %xmm15
    mulsd %xmm14, %xmm15
    divsd %xmm14, %xmm15
    movsd %xmm15, -640(%rbp)  # U*L2

    movsd %xmm0, %xmm15
    mulsd %xmm3, %xmm15
    mulsd %xmm14, %xmm15
    divsd %xmm14, %xmm15
    movsd %xmm15, -648(%rbp)  # U*L3

    movsd -448(%rbp), %xmm15
    mulsd %xmm14, %xmm15
    movsd -616(%rbp), %xmm14
    mulsd -600(%rbp), %xmm14
    addsd %xmm14, %xmm15
    movsd %xmm4, %xmm14
    mulsd %xmm1, %xmm14
    subsd %xmm14, %xmm15
    movsd -432(%rbp), %xmm14
    subsd -600(%rbp), %xmm14
    divsd %xmm14, %xmm15
    movsd %xmm15, -656(%rbp)  # U*L4

    # Compute U*_R
    movsd -440(%rbp), %xmm14
    subsd %xmm8, %xmm14      # NR
    movsd %xmm7, %xmm15
    mulsd %xmm14, %xmm15
    movsd -440(%rbp), %xmm14
    subsd -600(%rbp), %xmm14 # DR
    divsd %xmm14, %xmm15
    movsd %xmm15, -664(%rbp)  # U*R0

    mulsd -600(%rbp), %xmm15
    movsd %xmm15, -672(%rbp)  # U*R1

    movsd %xmm7, %xmm15
    mulsd %xmm9, %xmm15
    mulsd %xmm14, %xmm15
    divsd %xmm14, %xmm15
    movsd %xmm15, -680(%rbp)  # U*R2

    movsd %xmm7, %xmm15
    mulsd %xmm10, %xmm15
    mulsd %xmm14, %xmm15
    divsd %xmm14, %xmm15
    movsd %xmm15, -688(%rbp)  # U*R3

    movsd -456(%rbp), %xmm15
    mulsd %xmm14, %xmm15
    movsd -616(%rbp), %xmm14
    mulsd -600(%rbp), %xmm14
    addsd %xmm14, %xmm15
    movsd %xmm11, %xmm14
    mulsd %xmm8, %xmm14
    subsd %xmm14, %xmm15
    movsd -440(%rbp), %xmm14
    subsd -600(%rbp), %xmm14
    divsd %xmm14, %xmm15
    movsd %xmm15, -696(%rbp)  # U*R4

    # Choose
    movsd -432(%rbp), %xmm14
    xorpd %xmm15, %xmm15
    ucomisd %xmm15, %xmm14
    jae .Luse_FL

    movsd -600(%rbp), %xmm14
    ucomisd %xmm15, %xmm14
    jae .Luse_starL

    movsd -440(%rbp), %xmm14
    ucomisd %xmm15, %xmm14
    jae .Luse_starR

    # else FR
    movsd -504(%rbp), %xmm0
    movsd -512(%rbp), %xmm1
    movsd -520(%rbp), %xmm2
    movsd -528(%rbp), %xmm3
    movsd -536(%rbp), %xmm4
    jmp .Lafter_riemann

.Luse_FL:
    movsd -464(%rbp), %xmm0
    movsd -472(%rbp), %xmm1
    movsd -480(%rbp), %xmm2
    movsd -488(%rbp), %xmm3
    movsd -496(%rbp), %xmm4
    jmp .Lafter_riemann

.Luse_starL:
    # F = FL + SL*(U*_L - UL)
    # UL = (rhoL, rhoL*uL, rhoL*vL, rhoL*wL, EL)
    movsd -464(%rbp), %xmm0
    movsd -624(%rbp), %xmm14
    movsd -328(%rbp), %xmm15
    subsd %xmm15, %xmm14
    movsd -432(%rbp), %xmm15
    mulsd %xmm14, %xmm15
    addsd %xmm15, %xmm0
    movsd %xmm0, -704(%rbp)

    movsd -472(%rbp), %xmm1
    movsd -632(%rbp), %xmm14
    movsd -328(%rbp), %xmm15
    mulsd -336(%rbp), %xmm15
    subsd %xmm15, %xmm14
    movsd -432(%rbp), %xmm15
    mulsd %xmm14, %xmm15
    addsd %xmm15, %xmm1

    movsd -480(%rbp), %xmm2
    movsd -640(%rbp), %xmm14
    movsd -328(%rbp), %xmm15
    mulsd -344(%rbp), %xmm15
    subsd %xmm15, %xmm14
    movsd -432(%rbp), %xmm15
    mulsd %xmm14, %xmm15
    addsd %xmm15, %xmm2

    movsd -488(%rbp), %xmm3
    movsd -648(%rbp), %xmm14
    movsd -328(%rbp), %xmm15
    mulsd -352(%rbp), %xmm15
    subsd %xmm15, %xmm14
    movsd -432(%rbp), %xmm15
    mulsd %xmm14, %xmm15
    addsd %xmm15, %xmm3

    movsd -496(%rbp), %xmm4
    movsd -656(%rbp), %xmm14
    movsd -448(%rbp), %xmm15
    subsd %xmm15, %xmm14
    movsd -432(%rbp), %xmm15
    mulsd %xmm14, %xmm15
    addsd %xmm15, %xmm4

    movsd -704(%rbp), %xmm0
    jmp .Lafter_riemann

.Luse_starR:
    # F = FR + SR*(U*_R - UR)
    movsd -504(%rbp), %xmm0
    movsd -664(%rbp), %xmm14
    movsd -360(%rbp), %xmm15
    subsd %xmm15, %xmm14
    movsd -440(%rbp), %xmm15
    mulsd %xmm14, %xmm15
    addsd %xmm15, %xmm0
    movsd %xmm0, -704(%rbp)

    movsd -512(%rbp), %xmm1
    movsd -672(%rbp), %xmm14
    movsd -360(%rbp), %xmm15
    mulsd -368(%rbp), %xmm15
    subsd %xmm15, %xmm14
    movsd -440(%rbp), %xmm15
    mulsd %xmm14, %xmm15
    addsd %xmm15, %xmm1

    movsd -520(%rbp), %xmm2
    movsd -680(%rbp), %xmm14
    movsd -360(%rbp), %xmm15
    mulsd -376(%rbp), %xmm15
    subsd %xmm15, %xmm14
    movsd -440(%rbp), %xmm15
    mulsd %xmm14, %xmm15
    addsd %xmm15, %xmm2

    movsd -528(%rbp), %xmm3
    movsd -688(%rbp), %xmm14
    movsd -360(%rbp), %xmm15
    mulsd -384(%rbp), %xmm15
    subsd %xmm15, %xmm14
    movsd -440(%rbp), %xmm15
    mulsd %xmm14, %xmm15
    addsd %xmm15, %xmm3

    movsd -536(%rbp), %xmm4
    movsd -696(%rbp), %xmm14
    movsd -456(%rbp), %xmm15
    subsd %xmm15, %xmm14
    movsd -440(%rbp), %xmm15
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
    # Artificial viscosity, using original values
    movsd -328(%rbp), %xmm5   # rhoL
    movsd -336(%rbp), %xmm6   # uL
    movsd -344(%rbp), %xmm7   # vL
    movsd -352(%rbp), %xmm8   # wL
    movsd -360(%rbp), %xmm9   # rhoR
    movsd -368(%rbp), %xmm10  # uR
    movsd -376(%rbp), %xmm11  # vR
    movsd -384(%rbp), %xmm12  # wR

    # EL, ER from saved
    movsd -448(%rbp), %xmm13
    movsd -456(%rbp), %xmm14

    # nu = cvisc * max(uL-uR, 0)
    movsd -64(%rbp), %xmm15
    movsd %xmm6, %xmm0
    subsd %xmm10, %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, -704(%rbp)   # nu

    # F0 += nu*(rhoL-rhoR)
    movsd %xmm0, %xmm1
    movsd %xmm5, %xmm2
    subsd %xmm9, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    # F1 += nu*(rhoL*uL - rhoR*uR)
    movsd %xmm0, %xmm1
    movsd %xmm5, %xmm2
    mulsd %xmm6, %xmm2
    movsd %xmm9, %xmm3
    mulsd %xmm10, %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm1

    # F2 += nu*(rhoL*vL - rhoR*vR)
    movsd %xmm0, %xmm2
    movsd %xmm5, %xmm3
    mulsd %xmm7, %xmm3
    movsd %xmm9, %xmm4
    mulsd %xmm11, %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm2

    # F3 += nu*(rhoL*wL - rhoR*wR)
    movsd %xmm0, %xmm3
    movsd %xmm5, %xmm4
    mulsd %xmm8, %xmm4
    movsd %xmm9, %xmm10
    mulsd %xmm12, %xmm10
    subsd %xmm10, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm3

    # F4 += nu*(EL - ER)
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

# Compute f~ for j in %rax, result in %xmm0
compute_ft:
    movq %rax, %r8
    movq -16(%rbp), %rsi

    # Load p_{j-2}, p_{j-1}, p_j, p_{j+1}, p_{j+2}
    leaq -2(%r8), %rdx
    addq $4, %rdx
    imulq $7, %rdx
    addq $4, %rdx
    movsd (%rsi,%rdx,8), %xmm1   # p_{j-2}

    leaq -1(%r8), %rdx
    addq $4, %rdx
    imulq $7, %rdx
    addq $4, %rdx
    movsd (%rsi,%rdx,8), %xmm2   # p_{j-1}

    leaq 0(%r8), %rdx
    addq $4, %rdx
    imulq $7, %rdx
    addq $4, %rdx
    movsd (%rsi,%rdx,8), %xmm3   # p_j

    leaq 1(%r8), %rdx
    addq $4, %rdx
    imulq $7, %rdx
    addq $4, %rdx
    movsd (%rsi,%rdx,8), %xmm4   # p_{j+1}

    leaq 2(%r8), %rdx
    addq $4, %rdx
    imulq $7, %rdx
    addq $4, %rdx
    movsd (%rsi,%rdx,8), %xmm5   # p_{j+2}

    # gamma_j
    leaq 0(%r8), %rdx
    addq $4, %rdx
    imulq $7, %rdx
    addq $5, %rdx
    movsd (%rsi,%rdx,8), %xmm0

    # u_{j-1}, u_{j+1}
    leaq -1(%r8), %rdx
    addq $4, %rdx
    imulq $7, %rdx
    addq $1, %rdx
    movsd (%rsi,%rdx,8), %xmm14

    leaq 1(%r8), %rdx
    addq $4, %rdx
    imulq $7, %rdx
    addq $1, %rdx
    movsd (%rsi,%rdx,8), %xmm13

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

    # b
    movsd %xmm6, %xmm9
    divsd %xmm7, %xmm9

    # Z = delta_p / (gamma_j * p_j)
    mulsd %xmm0, %xmm3
    movsd %xmm6, %xmm10
    divsd %xmm3, %xmm10

    # a = max(0, min(1, (0.85-b)/0.10))
    movsd .Lp85(%rip), %xmm11
    subsd %xmm9, %xmm11
    movsd .Lp10(%rip), %xmm12
    divsd %xmm12, %xmm11
    xorpd %xmm12, %xmm12
    maxsd %xmm12, %xmm11
    movsd .Lone(%rip), %xmm12
    minsd %xmm12, %xmm11

    # check u_{j+1} < u_{j-1}
    ucomisd %xmm14, %xmm13
    jae .Lft_skip

    # f~ = max(a, min(1, (0.75-Z)/0.50))
    movsd .Lp75(%rip), %xmm15
    subsd %xmm10, %xmm15
    movsd .Lp50(%rip), %xmm16
    divsd %xmm16, %xmm15
    maxsd %xmm11, %xmm15
    movsd .Lone(%rip), %xmm16
    minsd %xmm16, %xmm15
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
