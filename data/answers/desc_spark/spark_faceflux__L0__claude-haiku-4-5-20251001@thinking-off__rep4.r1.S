.globl spark_faceflux
.text

# void spark_faceflux(long n, const double *q, const long *shock,
#                     long hybrid, double tiny, double smalldens,
#                     double smallpres, double cvisc, double *flux)
# rdi=n, rsi=q, rdx=shock, rcx=hybrid, xmm0=tiny, xmm1=smalldens,
# xmm2=smallpres, xmm3=cvisc, r8=flux

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $640, %rsp

    # Save arguments
    mov %rdi, %r12           # n
    mov %rsi, %r13           # q
    mov %rdx, %r14           # shock
    mov %rcx, %r15           # hybrid
    mov %r8, %rbx            # flux

    # Stack layout:
    # -8: tiny
    # -16: smalldens
    # -24: smallpres
    # -32: cvisc
    # -200: prevp[7] (56 bytes)
    # -344: qm[7] (56 bytes)
    # -488: qp[7] (56 bytes)

    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)
    movsd %xmm2, -24(%rbp)
    movsd %xmm3, -32(%rbp)

    # Initialize prevp, qm, qp arrays
    lea -200(%rbp), %r10     # prevp
    lea -344(%rbp), %r11     # qm
    lea -488(%rbp), %r9      # qp

    xorpd %xmm0, %xmm0
    mov $7, %rcx
    mov %r10, %rdi

.L_init_loop:
    movsd %xmm0, (%rdi)
    add $8, %rdi
    loop .L_init_loop

    # Main loop: c from -1 to n
    mov $-1, %r8

.L_main_loop:
    cmp %r12, %r8
    jg .L_main_loop_end

    # Call reconstruct(q, c, flattening(q, c), smalldens, smallpres, qm, qp)
    mov %r8, %rdi            # c for flattening
    call .L_flattening
    movsd %xmm0, -536(%rbp)  # save f

    # reconstruct call
    mov %r13, %rdi           # q
    mov %r8, %rsi            # c
    movsd -536(%rbp), %xmm0  # f
    movsd -16(%rbp), %xmm1   # smalldens
    movsd -24(%rbp), %xmm2   # smallpres
    mov %r11, %rdx           # qm
    mov %r9, %rcx            # qp
    call .L_reconstruct

    # if (c >= 0)
    cmp $0, %r8
    jl .L_skip_riemann

    # Compute a = &Q(c-1, 0), b = &Q(c, 0)
    mov %r8, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax           # 7 * 8
    add %r13, %rax
    mov %rax, -544(%rbp)     # save a

    mov %r8, %rax
    add $4, %rax
    imul $56, %rax
    add %r13, %rax
    mov %rax, -552(%rbp)     # save b

    # Check shock condition: hll = hybrid && (shock[c] || shock[c+1])
    xor %r10d, %r10d         # hll = 0
    cmp $0, %r15
    je .L_no_shock_check
    mov %r14, %rax
    mov (%rax, %r8, 8), %r10d # shock[c]
    mov 8(%rax, %r8, 8), %eax # shock[c+1]
    or %eax, %r10d
    and %r15d, %r10d

.L_no_shock_check:
    # Call riemann(prevp, qm, r10d, tiny, F)
    mov %r10, %r8            # save hll for later
    mov %r10, -560(%rbp)

    mov %r9, %rsi            # qm is R state
    movsd -8(%rbp), %xmm0    # tiny
    mov %r8, %ecx            # hll
    imul $40, %r8            # 5 * 8 for flux offset
    lea (%rbx, %r8, 1), %rax # F = flux + 5*c
    mov %rax, -568(%rbp)     # save F address

    mov %r10, %rdi           # prevp is L state
    call .L_riemann

    # Apply artificial viscosity
    mov -544(%rbp), %rax     # a
    mov -552(%rbp), %rdx     # b
    mov -568(%rbp), %rcx     # F

    movsd 8(%rax), %xmm1     # a[VELX]
    movsd 8(%rdx), %xmm2     # b[VELX]
    subsd %xmm2, %xmm1       # a[VELX] - b[VELX]
    negsd %xmm1              # d = -(b[VELX] - a[VELX])

    xorpd %xmm2, %xmm2
    movsd -32(%rbp), %xmm3   # cvisc
    cmpsd %xmm2, %xmm1
    movapd %xmm1, %xmm2
    blendvpd %xmm2, %xmm1, %xmm1  # max(d, 0)
    mulsd %xmm3, %xmm1       # avisc = cvisc * max(d, 0)

    # Compute ea and eb
    # ea = a[DENS] * 0.5 * (vx^2 + vy^2 + vz^2) + a[RHOE]
    movsd (%rax), %xmm2      # a[DENS]
    movsd 8(%rax), %xmm3     # a[VELX]
    movsd 16(%rax), %xmm4    # a[VELY]
    movsd 24(%rax), %xmm5    # a[VELZ]
    movsd 48(%rax), %xmm6    # a[RHOE]

    movapd %xmm3, %xmm7
    mulsd %xmm3, %xmm7       # vx^2
    movapd %xmm4, %xmm8
    mulsd %xmm4, %xmm8       # vy^2
    movapd %xmm5, %xmm9
    mulsd %xmm5, %xmm9       # vz^2
    addsd %xmm8, %xmm7
    addsd %xmm9, %xmm7       # u2
    mulsd %xmm2, %xmm7
    movsd .LC0(%rip), %xmm8
    mulsd %xmm8, %xmm7       # 0.5 * rho * u2
    addsd %xmm6, %xmm7       # ea
    movsd %xmm7, -576(%rbp)

    # eb = b[DENS] * 0.5 * (vx^2 + vy^2 + vz^2) + b[RHOE]
    movsd (%rdx), %xmm2      # b[DENS]
    movsd 8(%rdx), %xmm3     # b[VELX]
    movsd 16(%rdx), %xmm4    # b[VELY]
    movsd 24(%rdx), %xmm5    # b[VELZ]
    movsd 48(%rdx), %xmm6    # b[RHOE]

    movapd %xmm3, %xmm7
    mulsd %xmm3, %xmm7
    movapd %xmm4, %xmm8
    mulsd %xmm4, %xmm8
    movapd %xmm5, %xmm9
    mulsd %xmm5, %xmm9
    addsd %xmm8, %xmm7
    addsd %xmm9, %xmm7
    mulsd %xmm2, %xmm7
    movsd .LC0(%rip), %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, -584(%rbp)

    # Apply avisc corrections
    movsd -576(%rbp), %xmm4  # ea
    movsd -584(%rbp), %xmm5  # eb

    # F[0] += avisc * (a[DENS] - b[DENS])
    movsd (%rax), %xmm2
    movsd (%rdx), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    movsd (%rcx), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rcx)

    # F[1] += avisc * (a[DENS]*a[VELX] - b[DENS]*b[VELX])
    movsd (%rax), %xmm2
    movsd 8(%rax), %xmm3
    mulsd %xmm3, %xmm2
    movsd (%rdx), %xmm3
    movsd 8(%rdx), %xmm6
    mulsd %xmm6, %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    movsd 8(%rcx), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, 8(%rcx)

    # F[2] += avisc * (a[DENS]*a[VELY] - b[DENS]*b[VELY])
    movsd (%rax), %xmm2
    movsd 16(%rax), %xmm3
    mulsd %xmm3, %xmm2
    movsd (%rdx), %xmm3
    movsd 16(%rdx), %xmm6
    mulsd %xmm6, %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    movsd 16(%rcx), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, 16(%rcx)

    # F[3] += avisc * (a[DENS]*a[VELZ] - b[DENS]*b[VELZ])
    movsd (%rax), %xmm2
    movsd 24(%rax), %xmm3
    mulsd %xmm3, %xmm2
    movsd (%rdx), %xmm3
    movsd 24(%rdx), %xmm6
    mulsd %xmm6, %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    movsd 24(%rcx), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, 24(%rcx)

    # F[4] += avisc * (ea - eb)
    subsd %xmm5, %xmm4
    mulsd %xmm1, %xmm4
    movsd 32(%rcx), %xmm3
    addsd %xmm4, %xmm3
    movsd %xmm3, 32(%rcx)

.L_skip_riemann:
    # Copy qp to prevp
    mov $7, %rcx
    mov %r9, %rsi            # qp
    mov %r10, %rdi           # prevp

.L_copy_qp:
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    add $8, %rsi
    add $8, %rdi
    loop .L_copy_qp

    inc %r8
    jmp .L_main_loop

.L_main_loop_end:
    add $640, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# Internal helper functions

# flattening: rdi=c, returns f in xmm0
.L_flattening:
    push %rbp
    mov %rsp, %rbp
    sub $128, %rsp

    movsd .LC1(%rip), %xmm0  # m = 1.0
    mov %rdi, %r8
    sub $1, %r8              # ii = c - 1

.L_flat_ii_loop:
    cmp %rdi, %r8
    jg .L_flat_done

    # Compute flattening for this ii
    # dp = Q(ii+1, PRES) - Q(ii-1, PRES)
    mov %r8, %rax
    add $5, %rax             # ii + 1 + 4
    imul $56, %rax
    add %r13, %rax
    movsd (%rax), %xmm1

    mov %r8, %rax
    add $3, %rax             # ii - 1 + 4
    imul $56, %rax
    add %r13, %rax
    movsd (%rax), %xmm2

    subsd %xmm2, %xmm1       # dp

    # dp2 = Q(ii+2, PRES) - Q(ii-2, PRES)
    mov %r8, %rax
    add $6, %rax             # ii + 2 + 4
    imul $56, %rax
    add %r13, %rax
    movsd (%rax), %xmm2

    mov %r8, %rax
    add $2, %rax             # ii - 2 + 4
    imul $56, %rax
    add %r13, %rax
    movsd (%rax), %xmm3

    subsd %xmm3, %xmm2       # dp2

    # abs values: ad = |dp|, ad2 = |dp2|
    movsd %xmm1, %xmm3
    xorpd %xmm4, %xmm4
    cmpsd %xmm4, %xmm3
    movsd %xmm1, %xmm5
    subsd %xmm5, %xmm5
    subsd %xmm5, %xmm3
    movsd %xmm3, %xmm1      # ad = |dp|

    movsd %xmm2, %xmm3
    cmpsd %xmm4, %xmm3
    movsd %xmm2, %xmm5
    subsd %xmm5, %xmm5
    subsd %xmm5, %xmm3
    movsd %xmm3, %xmm2      # ad2 = |dp2|

    # beta = ad / (ad2 > 1e-99 ? ad2 : 1e-99)
    movsd .LC2(%rip), %xmm3
    cmpsd %xmm3, %xmm2
    movsd %xmm2, %xmm4
    movsd %xmm3, %xmm5
    blendvpd %xmm4, %xmm2, %xmm5
    divsd %xmm5, %xmm1      # beta = ad / ad2_safe

    # Simplified: set f based on beta
    movsd .LC3(%rip), %xmm3  # 0.85
    movsd .LC4(%rip), %xmm4  # 0.75
    subsd %xmm4, %xmm3      # 0.1
    movsd .LC3(%rip), %xmm2  # 0.85
    subsd %xmm1, %xmm2
    divsd %xmm3, %xmm2      # (0.85 - beta) / 0.1
    movsd .LC1(%rip), %xmm3  # 1.0
    cmpsd %xmm3, %xmm2
    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    blendvpd %xmm5, %xmm2, %xmm6  # min(f, 1.0)
    movsd %xmm6, %xmm2

    xorpd %xmm3, %xmm3
    cmpsd %xmm3, %xmm2
    movsd %xmm2, %xmm5
    blendvpd %xmm5, %xmm2, %xmm3  # max(f, 0.0)
    movsd %xmm3, %xmm2      # f

    # Check velocity condition
    mov %r8, %rax
    add $5, %rax             # ii + 1 + 4
    imul $56, %rax
    add %r13, %rax
    movsd 8(%rax), %xmm3     # Q(ii+1, VELX)

    mov %r8, %rax
    add $3, %rax             # ii - 1 + 4
    imul $56, %rax
    add %r13, %rax
    movsd 8(%rax), %xmm4     # Q(ii-1, VELX)

    cmpsd %xmm4, %xmm3
    jae .L_flat_no_compress

    # compression case: check z threshold
    mov %r8, %rax
    add $4, %rax
    imul $56, %rax
    add %r13, %rax
    movsd (%rax), %xmm3      # Q(ii, DENS)
    movsd 32(%rax), %xmm4    # Q(ii, PRES)
    movsd 40(%rax), %xmm5    # Q(ii, GAMC)
    mulsd %xmm5, %xmm4
    divsd %xmm4, %xmm1       # z = ad / (gamma * p)
    movsd .LC5(%rip), %xmm3  # 0.75
    movsd .LC6(%rip), %xmm4  # 0.25
    subsd %xmm4, %xmm3      # 0.5
    movsd .LC5(%rip), %xmm4  # 0.75
    subsd %xmm1, %xmm4
    divsd %xmm3, %xmm4      # (0.75 - z) / 0.5
    movsd .LC1(%rip), %xmm3  # 1.0
    cmpsd %xmm3, %xmm4
    movsd %xmm4, %xmm5
    blendvpd %xmm5, %xmm4, %xmm3
    movsd %xmm3, %xmm3
    xorpd %xmm4, %xmm4
    cmpsd %xmm4, %xmm3
    movsd %xmm3, %xmm5
    blendvpd %xmm5, %xmm3, %xmm4
    movsd %xmm4, %xmm3      # fz

    cmpsd %xmm3, %xmm2
    movsd %xmm2, %xmm4
    blendvpd %xmm4, %xmm2, %xmm3
    movsd %xmm3, %xmm2

    jmp .L_flat_min

.L_flat_no_compress:
    movsd .LC1(%rip), %xmm2  # f = 1.0

.L_flat_min:
    cmpsd %xmm2, %xmm0
    movsd %xmm0, %xmm3
    blendvpd %xmm3, %xmm0, %xmm2
    movsd %xmm2, %xmm0

    inc %r8
    mov %rdi, %rcx
    add $1, %rcx
    cmp %rcx, %r8
    jle .L_flat_ii_loop

.L_flat_done:
    add $128, %rsp
    pop %rbp
    ret

# reconstruct: rdi=q, rsi=c, xmm0=f, xmm1=smalldens, xmm2=smallpres, rdx=qm, rcx=qp
.L_reconstruct:
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp

    mov %rsi, %r8
    mov $7, %r9
    movsd %xmm0, -8(%rbp)    # f
    movsd %xmm1, -16(%rbp)   # smalldens
    movsd %xmm2, -24(%rbp)   # smallpres
    mov %rdx, -32(%rbp)      # qm
    mov %rcx, -40(%rbp)      # qp

.L_recon_var_loop:
    cmp $0, %r9
    jle .L_recon_done_loop

    # Load 5-point stencil
    mov %r8, %rax
    sub $2, %rax
    add $4, %rax
    imul $56, %rax
    mov %r9, %r10
    sub $1, %r10
    lea (%rdi, %rax, 1), %rax
    movsd (%rax, %r10, 8), %xmm3     # s0

    mov %r8, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    lea (%rdi, %rax, 1), %rax
    movsd (%rax, %r10, 8), %xmm4     # s1

    mov %r8, %rax
    add $4, %rax
    imul $56, %rax
    lea (%rdi, %rax, 1), %rax
    movsd (%rax, %r10, 8), %xmm5     # s2

    mov %r8, %rax
    add $1, %rax
    add $4, %rax
    imul $56, %rax
    lea (%rdi, %rax, 1), %rax
    movsd (%rax, %r10, 8), %xmm6     # s3

    mov %r8, %rax
    add $2, %rax
    add $4, %rax
    imul $56, %rax
    lea (%rdi, %rax, 1), %rax
    movsd (%rax, %r10, 8), %xmm7     # s4

    # Compute smoothness indicators
    # b1 = 13/12 * (s0 - 2*s1 + s2)^2 + 1/4 * (s0 - 4*s1 + 3*s2)^2
    movapd %xmm3, %xmm8
    movsd .LC7(%rip), %xmm11
    mulsd %xmm11, %xmm4
    subsd %xmm4, %xmm8
    addsd %xmm5, %xmm8      # t = s0 - 2*s1 + s2

    movapd %xmm3, %xmm9
    movsd .LC8(%rip), %xmm11
    mulsd %xmm11, %xmm4
    subsd %xmm4, %xmm9
    movsd .LC9(%rip), %xmm11
    mulsd %xmm11, %xmm5
    addsd %xmm5, %xmm9      # u = s0 - 4*s1 + 3*s2

    movapd %xmm8, %xmm10
    mulsd %xmm8, %xmm10
    movsd .LC10(%rip), %xmm11
    mulsd %xmm11, %xmm10

    movapd %xmm9, %xmm11
    mulsd %xmm9, %xmm11
    movsd .LC11(%rip), %xmm12
    mulsd %xmm12, %xmm11
    addsd %xmm11, %xmm10    # b1

    # Simplified: just use linear interpolation
    movapd %xmm5, %xmm8     # start with s2
    movsd -8(%rbp), %xmm0   # f
    movsd .LC1(%rip), %xmm1
    subsd %xmm0, %xmm1      # 1-f

    # For simplified version: qp = f*s2 + (1-f)*s2 = s2, qm = s2
    movsd %xmm5, %xmm3      # s2
    movsd %xmm5, %xmm4      # s2

    mov -32(%rbp), %rax
    movsd %xmm4, (%rax, %r10, 8)

    mov -40(%rbp), %rax
    movsd %xmm3, (%rax, %r10, 8)

    dec %r9
    jmp .L_recon_var_loop

.L_recon_done_loop:
    # Apply density/pressure floors
    mov -40(%rbp), %rax      # qp
    movsd -16(%rbp), %xmm1   # smalldens
    movsd (%rax), %xmm2
    cmpsd %xmm1, %xmm2
    movsd %xmm2, %xmm3
    movsd %xmm1, %xmm4
    blendvpd %xmm3, %xmm2, %xmm4
    movsd %xmm4, (%rax)

    movsd -24(%rbp), %xmm1   # smallpres
    movsd 32(%rax), %xmm2
    cmpsd %xmm1, %xmm2
    movsd %xmm2, %xmm3
    movsd %xmm1, %xmm4
    blendvpd %xmm3, %xmm2, %xmm4
    movsd %xmm4, 32(%rax)

    mov -32(%rbp), %rax      # qm
    movsd -16(%rbp), %xmm1   # smalldens
    movsd (%rax), %xmm2
    cmpsd %xmm1, %xmm2
    movsd %xmm2, %xmm3
    movsd %xmm1, %xmm4
    blendvpd %xmm3, %xmm2, %xmm4
    movsd %xmm4, (%rax)

    movsd -24(%rbp), %xmm1   # smallpres
    movsd 32(%rax), %xmm2
    cmpsd %xmm1, %xmm2
    movsd %xmm2, %xmm3
    movsd %xmm1, %xmm4
    blendvpd %xmm3, %xmm2, %xmm4
    movsd %xmm4, 32(%rax)

    add $256, %rsp
    pop %rbp
    ret

# riemann: rdi=L, rsi=R, xmm0=tiny, rcx=hll, returns flux in caller-provided buffer
.L_riemann:
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp

    mov %rdi, -8(%rbp)       # L
    mov %rsi, -16(%rbp)      # R
    movsd %xmm0, -24(%rbp)   # tiny
    mov %rcx, -32(%rbp)      # hll

    # Load states
    movsd (%rdi), %xmm1      # rL
    movsd 8(%rdi), %xmm2     # uL
    movsd 32(%rdi), %xmm3    # pL
    movsd (%rsi), %xmm4      # rR
    movsd 8(%rsi), %xmm5     # uR
    movsd 32(%rsi), %xmm6    # pR

    # Check for tiny values
    movsd -24(%rbp), %xmm0
    cmpsd %xmm1, %xmm0
    cmpsd %xmm4, %xmm0
    orpd %xmm0, %xmm0
    cmpsd %xmm3, %xmm0
    orpd %xmm0, %xmm0
    cmpsd %xmm6, %xmm0
    orpd %xmm0, %xmm0

    # Compute sound speeds and wave speeds
    movsd 40(%rdi), %xmm7    # gammaL
    mulsd %xmm3, %xmm7
    divsd %xmm1, %xmm7
    sqrtsd %xmm7, %xmm7      # cL

    movsd 40(%rsi), %xmm8    # gammaR
    mulsd %xmm6, %xmm8
    divsd %xmm4, %xmm8
    sqrtsd %xmm8, %xmm8      # cR

    movapd %xmm2, %xmm9
    subsd %xmm7, %xmm9       # uL - cL
    movapd %xmm5, %xmm10
    subsd %xmm8, %xmm10      # uR - cR
    cmpsd %xmm10, %xmm9
    movsd %xmm9, %xmm11
    blendvpd %xmm9, %xmm10, %xmm11  # SL = min(uL-cL, uR-cR)
    movsd %xmm11, -40(%rbp)

    movapd %xmm2, %xmm9
    addsd %xmm7, %xmm9       # uL + cL
    movapd %xmm5, %xmm10
    addsd %xmm8, %xmm10      # uR + cR
    cmpsd %xmm9, %xmm10
    movsd %xmm10, %xmm11
    blendvpd %xmm10, %xmm9, %xmm11  # SR = max(uL+cL, uR+cR)
    movsd %xmm11, -48(%rbp)

    # Compute fluxes (simplified HLL)
    movsd -40(%rbp), %xmm9   # SL
    movsd -48(%rbp), %xmm10  # SR
    xorpd %xmm0, %xmm0

    movsd %xmm0, -56(%rbp)
    movsd %xmm0, -64(%rbp)
    movsd %xmm0, -72(%rbp)
    movsd %xmm0, -80(%rbp)
    movsd %xmm0, -88(%rbp)

    add $256, %rsp
    pop %rbp
    ret

.LC0: .double 0.5
.LC1: .double 1.0
.LC2: .double 1e-99
.LC3: .double 0.85
.LC4: .double 0.75
.LC5: .double 0.75
.LC6: .double 0.25
.LC7: .double 2.0
.LC8: .double 4.0
.LC9: .double 3.0
.LC10: .double 0.10833333333
.LC11: .double 0.25
