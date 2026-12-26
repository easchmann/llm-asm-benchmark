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

    # Save arguments in registers
    mov %rdi, %r12           # n
    mov %rsi, %r13           # q
    mov %rdx, %r14           # shock
    mov %rcx, %r15           # hybrid
    mov %r8, %rbx            # flux

    # Stack layout (relative to rbp):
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

    # Main loop: c from -1 to n
    mov $-1, %r8

.L_main_loop:
    cmp %r12, %r8
    jg .L_main_loop_end

    # Call flattening(q, c) - returns f in xmm0
    mov %r8, %rdi            # c
    call .L_flattening
    movsd %xmm0, -536(%rbp)  # save f

    # Call reconstruct(q, c, f, smalldens, smallpres, qm, qp)
    mov %r13, %rdi           # q
    mov %r8, %rsi            # c
    movsd -536(%rbp), %xmm0  # f
    movsd -16(%rbp), %xmm1   # smalldens
    movsd -24(%rbp), %xmm2   # smallpres
    lea -344(%rbp), %rdx     # qm
    lea -488(%rbp), %rcx     # qp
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

    # Compute shock offset: c+1 in shock array
    lea -344(%rbp), %r10     # qm (this will be qm for L state of riemann)
    lea -488(%rbp), %r11     # qp (this will be qp for R state of riemann)

    # Check shock condition: hll = hybrid && (shock[c] || shock[c+1])
    xor %r10d, %r10d         # hll = 0
    cmp $0, %r15
    je .L_no_shock_check
    mov %r14, %rax
    mov (%rax, %r8, 8), %r10d      # shock[c]
    mov 8(%rax, %r8, 8), %eax      # shock[c+1]
    or %eax, %r10d
    and %r15d, %r10d

.L_no_shock_check:
    # Call riemann(prevp, qm, hll, tiny, F)
    # prevp is in -200, qm is in -344
    mov %r10, -560(%rbp)    # save hll for later

    lea -200(%rbp), %rdi     # prevp (L state)
    lea -344(%rbp), %rsi     # qm (R state)
    movsd -8(%rbp), %xmm0    # tiny
    mov %r10d, %ecx          # hll
    imul $40, %r8            # 5 * 8 for flux offset
    lea (%rbx, %r8, 1), %rdx # F = flux + 5*c
    mov %rdx, -568(%rbp)     # save F address
    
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
    movapd %xmm1, %xmm4
    cmpsd %xmm2, %xmm4
    movsd %xmm1, %xmm5
    blendvpd %xmm4, %xmm5, %xmm2  # max(d, 0)
    mulsd %xmm3, %xmm2       # avisc = cvisc * max(d, 0)
    movsd %xmm2, -576(%rbp)  # save avisc

    # Compute ea
    movsd (%rax), %xmm1      # a[DENS]
    movsd 8(%rax), %xmm2     # a[VELX]
    movsd 16(%rax), %xmm3    # a[VELY]
    movsd 24(%rax), %xmm4    # a[VELZ]
    movsd 48(%rax), %xmm5    # a[RHOE]

    movapd %xmm2, %xmm6
    mulsd %xmm2, %xmm6       # vx^2
    movapd %xmm3, %xmm7
    mulsd %xmm3, %xmm7       # vy^2
    movapd %xmm4, %xmm8
    mulsd %xmm4, %xmm8       # vz^2
    addsd %xmm7, %xmm6
    addsd %xmm8, %xmm6       # u2
    mulsd %xmm1, %xmm6
    movsd .LC0(%rip), %xmm7
    mulsd %xmm7, %xmm6       # 0.5 * rho * u2
    addsd %xmm5, %xmm6       # ea
    movsd %xmm6, -584(%rbp)  # save ea

    # Compute eb
    movsd (%rdx), %xmm1      # b[DENS]
    movsd 8(%rdx), %xmm2     # b[VELX]
    movsd 16(%rdx), %xmm3    # b[VELY]
    movsd 24(%rdx), %xmm4    # b[VELZ]
    movsd 48(%rdx), %xmm5    # b[RHOE]

    movapd %xmm2, %xmm6
    mulsd %xmm2, %xmm6
    movapd %xmm3, %xmm7
    mulsd %xmm3, %xmm7
    movapd %xmm4, %xmm8
    mulsd %xmm4, %xmm8
    addsd %xmm7, %xmm6
    addsd %xmm8, %xmm6
    mulsd %xmm1, %xmm6
    movsd .LC0(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm5, %xmm6       # eb
    movsd %xmm6, -592(%rbp)  # save eb

    # F[0] += avisc * (a[DENS] - b[DENS])
    movsd -576(%rbp), %xmm0
    movsd (%rax), %xmm1
    movsd (%rdx), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd (%rcx), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rcx)

    # F[1] += avisc * (a[DENS]*a[VELX] - b[DENS]*b[VELX])
    movsd -576(%rbp), %xmm0
    movsd (%rax), %xmm1
    movsd 8(%rax), %xmm2
    mulsd %xmm2, %xmm1
    movsd (%rdx), %xmm2
    movsd 8(%rdx), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd 8(%rcx), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 8(%rcx)

    # F[2] += avisc * (a[DENS]*a[VELY] - b[DENS]*b[VELY])
    movsd -576(%rbp), %xmm0
    movsd (%rax), %xmm1
    movsd 16(%rax), %xmm2
    mulsd %xmm2, %xmm1
    movsd (%rdx), %xmm2
    movsd 16(%rdx), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd 16(%rcx), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 16(%rcx)

    # F[3] += avisc * (a[DENS]*a[VELZ] - b[DENS]*b[VELZ])
    movsd -576(%rbp), %xmm0
    movsd (%rax), %xmm1
    movsd 24(%rax), %xmm2
    mulsd %xmm2, %xmm1
    movsd (%rdx), %xmm2
    movsd 24(%rdx), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd 24(%rcx), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 24(%rcx)

    # F[4] += avisc * (ea - eb)
    movsd -576(%rbp), %xmm0
    movsd -584(%rbp), %xmm1
    movsd -592(%rbp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd 32(%rcx), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 32(%rcx)

.L_skip_riemann:
    # Copy qp to prevp
    lea -488(%rbp), %rsi     # qp
    lea -200(%rbp), %rdi     # prevp
    mov $7, %rcx

.L_copy_qp:
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    add $8, %rsi
    add $8, %rdi
    dec %rcx
    jnz .L_copy_qp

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

# flattening: rdi=c, uses r13=q, returns f in xmm0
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

    # Load pressure values for ii-1, ii, ii+1, ii-2, ii+2
    mov %r8, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 32(%rax), %xmm1    # Q(ii-1, PRES)

    mov %r8, %rax
    add $4, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 32(%rax), %xmm2    # Q(ii, PRES)

    mov %r8, %rax
    add $1, %rax
    add $4, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 32(%rax), %xmm3    # Q(ii+1, PRES)

    # dp = Q(ii+1, PRES) - Q(ii-1, PRES)
    movapd %xmm3, %xmm4
    subsd %xmm1, %xmm4       # dp

    # dp2 values
    mov %r8, %rax
    sub $2, %rax
    add $4, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 32(%rax), %xmm5    # Q(ii-2, PRES)

    mov %r8, %rax
    add $2, %rax
    add $4, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 32(%rax), %xmm6    # Q(ii+2, PRES)

    # dp2 = Q(ii+2, PRES) - Q(ii-2, PRES)
    movapd %xmm6, %xmm7
    subsd %xmm5, %xmm7       # dp2

    # Compute abs values
    movapd %xmm4, %xmm8
    xorpd %xmm9, %xmm9
    cmpsd %xmm9, %xmm8
    movapd %xmm4, %xmm10
    andpd %xmm8, %xmm10
    movapd %xmm8, %xmm11
    andnpd %xmm4, %xmm11
    orpd %xmm11, %xmm10
    movapd %xmm10, %xmm4     # ad = |dp|

    movapd %xmm7, %xmm8
    cmpsd %xmm9, %xmm8
    movapd %xmm7, %xmm10
    andpd %xmm8, %xmm10
    movapd %xmm8, %xmm11
    andnpd %xmm7, %xmm11
    orpd %xmm11, %xmm10
    movapd %xmm10, %xmm7     # ad2 = |dp2|

    # beta = ad / (ad2 > 1e-99 ? ad2 : 1e-99)
    movsd .LC2(%rip), %xmm8
    movapd %xmm7, %xmm9
    cmpsd %xmm8, %xmm9
    movsd %xmm7, %xmm10
    blendvpd %xmm9, %xmm10, %xmm8
    movapd %xmm4, %xmm5
    divsd %xmm8, %xmm5       # beta

    # Compute f based on beta
    movsd .LC3(%rip), %xmm8  # 0.85
    movsd .LC4(%rip), %xmm9  # 0.75
    movapd %xmm8, %xmm10
    subsd %xmm9, %xmm10      # 0.1
    movapd %xmm8, %xmm11
    subsd %xmm5, %xmm11      # (0.85 - beta)
    divsd %xmm10, %xmm11     # f = (0.85 - beta) / 0.1

    movsd .LC1(%rip), %xmm8  # 1.0
    cmpsd %xmm8, %xmm11
    movsd %xmm11, %xmm9
    blendvpd %xmm9, %xmm8, %xmm11  # min(f, 1.0)

    xorpd %xmm9, %xmm9
    cmpsd %xmm9, %xmm11
    movsd %xmm11, %xmm10
    blendvpd %xmm10, %xmm11, %xmm9  # max(f, 0)
    movapd %xmm9, %xmm11     # f

    # Check velocity condition
    mov %r8, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 8(%rax), %xmm8     # Q(ii-1, VELX)

    mov %r8, %rax
    add $1, %rax
    add $4, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 8(%rax), %xmm9     # Q(ii+1, VELX)

    cmpsd %xmm8, %xmm9
    jae .L_flat_no_compress

    # Compression case
    movapd %xmm4, %xmm8
    movsd .LC5(%rip), %xmm9  # 0.75
    movsd .LC6(%rip), %xmm10 # 0.25
    movapd %xmm9, %xmm5
    subsd %xmm10, %xmm5      # 0.5
    movapd %xmm9, %xmm6
    subsd %xmm4, %xmm6       # (0.75 - z) where z = ad / (gamma * p)

    mov %r8, %rax
    add $4, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 40(%rax), %xmm7    # Q(ii, GAMC)
    movsd 32(%rax), %xmm8    # Q(ii, PRES)
    mulsd %xmm7, %xmm8
    divsd %xmm8, %xmm4       # z = ad / (gamma * p)

    movapd %xmm9, %xmm8
    subsd %xmm4, %xmm8       # (0.75 - z)
    divsd %xmm5, %xmm8       # fz = (0.75 - z) / 0.5

    movsd .LC1(%rip), %xmm9  # 1.0
    cmpsd %xmm9, %xmm8
    movsd %xmm8, %xmm10
    blendvpd %xmm10, %xmm9, %xmm8

    xorpd %xmm9, %xmm9
    cmpsd %xmm9, %xmm8
    movsd %xmm8, %xmm10
    blendvpd %xmm10, %xmm8, %xmm9  # fz clamped

    cmpsd %xmm9, %xmm11
    movsd %xmm11, %xmm8
    blendvpd %xmm8, %xmm11, %xmm9  # max(f, fz)
    movapd %xmm9, %xmm11

    jmp .L_flat_min

.L_flat_no_compress:
    movsd .LC1(%rip), %xmm11 # f = 1.0

.L_flat_min:
    cmpsd %xmm11, %xmm0
    movsd %xmm0, %xmm8
    blendvpd %xmm8, %xmm11, %xmm0  # m = min(m, f)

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

    mov %r9, %r10
    sub $1, %r10

    # Load 5-point stencil for variable r10
    mov %r8, %rax
    sub $2, %rax
    add $4, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd (%rax, %r10, 8), %xmm3     # s0

    mov %r8, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd (%rax, %r10, 8), %xmm4     # s1

    mov %r8, %rax
    add $4, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd (%rax, %r10, 8), %xmm5     # s2

    mov %r8, %rax
    add $1, %rax
    add $4, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd (%rax, %r10, 8), %xmm6     # s3

    mov %r8, %rax
    add $2, %rax
    add $4, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd (%rax, %r10, 8), %xmm7     # s4

    # Compute smoothness indicators
    # b1 = 13/12 * (s0 - 2*s1 + s2)^2 + 1/4 * (s0 - 4*s1 + 3*s2)^2
    movapd %xmm3, %xmm8
    movsd .LC7(%rip), %xmm11
    movapd %xmm4, %xmm9
    mulsd %xmm11, %xmm9
    subsd %xmm9, %xmm8
    addsd %xmm5, %xmm8      # t = s0 - 2*s1 + s2

    movapd %xmm3, %xmm9
    movsd .LC8(%rip), %xmm11
    movapd %xmm4, %xmm12
    mulsd %xmm11, %xmm12
    subsd %xmm12, %xmm9
    movsd .LC9(%rip), %xmm11
    movapd %xmm5, %xmm12
    mulsd %xmm11, %xmm12
    addsd %xmm12, %xmm9     # u = s0 - 4*s1 + 3*s2

    movapd %xmm8, %xmm11
    mulsd %xmm8, %xmm11
    movsd .LC10(%rip), %xmm12
    mulsd %xmm12, %xmm11

    movapd %xmm9, %xmm12
    mulsd %xmm9, %xmm12
    movsd .LC11(%rip), %xmm13
    mulsd %xmm13, %xmm12
    addsd %xmm12, %xmm11    # b1

    # b2 = 13/12 * (s1 - 2*s2 + s3)^2 + 1/4 * (s1 - s3)^2
    movapd %xmm4, %xmm8
    movsd .LC7(%rip), %xmm12
    movapd %xmm5, %xmm9
    mulsd %xmm12, %xmm9
    subsd %xmm9, %xmm8
    addsd %xmm6, %xmm8      # t = s1 - 2*s2 + s3

    movapd %xmm4, %xmm9
    subsd %xmm6, %xmm9      # u = s1 - s3

    movapd %xmm8, %xmm12
    mulsd %xmm8, %xmm12
    movsd .LC10(%rip), %xmm13
    mulsd %xmm13, %xmm12

    movapd %xmm9, %xmm13
    mulsd %xmm9, %xmm13
    movsd .LC11(%rip), %xmm14
    mulsd %xmm14, %xmm13
    addsd %xmm13, %xmm12    # b2

    # b3 = 13/12 * (s2 - 2*s3 + s4)^2 + 1/4 * (3*s2 - 4*s3 + s4)^2
    movapd %xmm5, %xmm8
    movsd .LC7(%rip), %xmm13
    movapd %xmm6, %xmm9
    mulsd %xmm13, %xmm9
    subsd %xmm9, %xmm8
    addsd %xmm7, %xmm8      # t = s2 - 2*s3 + s4

    movsd .LC9(%rip), %xmm9
    movapd %xmm5, %xmm13
    mulsd %xmm9, %xmm13
    movsd .LC8(%rip), %xmm9
    movapd %xmm6, %xmm14
    mulsd %xmm9, %xmm14
    subsd %xmm14, %xmm13
    addsd %xmm7, %xmm13     # u = 3*s2 - 4*s3 + s4

    movapd %xmm8, %xmm14
    mulsd %xmm8, %xmm14
    movsd .LC10(%rip), %xmm9
    mulsd %xmm9, %xmm14

    movapd %xmm13, %xmm9
    mulsd %xmm13, %xmm9
    movsd .LC11(%rip), %xmm10
    mulsd %xmm10, %xmm9
    addsd %xmm9, %xmm14     # b3

    # tau = |b1 - b3|
    movapd %xmm11, %xmm9
    subsd %xmm14, %xmm9
    xorpd %xmm10, %xmm10
    cmpsd %xmm10, %xmm9
    movsd %xmm9, %xmm10
    andpd %xmm9, %xmm10
    movapd %xmm9, %xmm13
    andnpd %xmm9, %xmm13
    orpd %xmm13, %xmm10
    movapd %xmm10, %xmm9    # tau

    # Adjust smoothness indicators: b1 = 1.0 + tau / (b1 + 1e-36)
    movapd %xmm11, %xmm8
    movsd .LC12(%rip), %xmm10  # 1e-36
    addsd %xmm10, %xmm8
    movapd %xmm9, %xmm13
    divsd %xmm8, %xmm13
    movsd .LC1(%rip), %xmm8
    addsd %xmm13, %xmm8
    movapd %xmm8, %xmm11    # b1

    movapd %xmm12, %xmm8
    movsd .LC12(%rip), %xmm10
    addsd %xmm10, %xmm8
    movapd %xmm9, %xmm13
    divsd %xmm8, %xmm13
    movsd .LC1(%rip), %xmm8
    addsd %xmm13, %xmm8
    movapd %xmm8, %xmm12    # b2

    movapd %xmm14, %xmm8
    movsd .LC12(%rip), %xmm10
    addsd %xmm10, %xmm8
    movapd %xmm9, %xmm13
    divsd %xmm8, %xmm13
    movsd .LC1(%rip), %xmm8
    addsd %xmm13, %xmm8
    movapd %xmm8, %xmm14    # b3

    # Weights: a1 = 0.1 * b1, a2 = 0.6 * b2, a3 = 0.3 * b3
    movsd .LC13(%rip), %xmm8
    movapd %xmm11, %xmm9
    mulsd %xmm8, %xmm9     # a1 = 0.1 * b1

    movsd .LC14(%rip), %xmm8
    movapd %xmm12, %xmm10
    mulsd %xmm8, %xmm10    # a2 = 0.6 * b2

    movsd .LC15(%rip), %xmm8
    movapd %xmm14, %xmm13
    mulsd %xmm8, %xmm13    # a3 = 0.3 * b3

    # inv = 1.0 / (a1 + a2 + a3)
    movapd %xmm9, %xmm8
    addsd %xmm10, %xmm8
    addsd %xmm13, %xmm8
    movsd .LC1(%rip), %xmm14
    divsd %xmm8, %xmm14    # inv

    # Compute up (right-biased)
    # up = inv * a1 * (2/6 * s0 - 7/6 * s1 + 11/6 * s2)
    #    + inv * a2 * (-1/6 * s1 + 5/6 * s2 + 2/6 * s3)
    #    + inv * a3 * (2/6 * s2 + 5/6 * s3 - 1/6 * s4)

    movsd .LC16(%rip), %xmm8   # 2/6
    movapd %xmm3, %xmm11
    mulsd %xmm8, %xmm11
    movsd .LC17(%rip), %xmm8   # 7/6
    movapd %xmm4, %xmm12
    mulsd %xmm8, %xmm12
    subsd %xmm12, %xmm11
    movsd .LC18(%rip), %xmm8   # 11/6
    movapd %xmm5, %xmm12
    mulsd %xmm8, %xmm12
    addsd %xmm12, %xmm11
    mulsd %xmm9, %xmm11
    mulsd %xmm14, %xmm11    # contribution from a1

    movsd .LC19(%rip), %xmm8   # -1/6
    movapd %xmm4, %xmm12
    mulsd %xmm8, %xmm12
    movsd .LC20(%rip), %xmm8   # 5/6
    movapd %xmm5, %xmm13
    mulsd %xmm8, %xmm13
    addsd %xmm13, %xmm12
    movsd .LC16(%rip), %xmm8   # 2/6
    movapd %xmm6, %xmm13
    mulsd %xmm8, %xmm13
    addsd %xmm13, %xmm12
    mulsd %xmm10, %xmm12
    mulsd %xmm14, %xmm12    # contribution from a2
    addsd %xmm12, %xmm11

    movsd .LC16(%rip), %xmm8   # 2/6
    movapd %xmm5, %xmm12
    mulsd %xmm8, %xmm12
    movsd .LC20(%rip), %xmm8   # 5/6
    movapd %xmm6, %xmm13
    mulsd %xmm8, %xmm13
    addsd %xmm13, %xmm12
    movsd .LC19(%rip), %xmm8   # -1/6
    movapd %xmm7, %xmm13
    mulsd %xmm8, %xmm13
    addsd %xmm13, %xmm12
    mulsd %xmm13, %xmm12
    mulsd %xmm14, %xmm12    # contribution from a3
    addsd %xmm12, %xmm11    # up = sum

    # Apply flattening: up = f * up + (1 - f) * s2
    movsd -8(%rbp), %xmm8   # f
    movapd %xmm11, %xmm9
    mulsd %xmm8, %xmm9
    movsd .LC1(%rip), %xmm10
    subsd %xmm8, %xmm10     # 1 - f
    movapd %xmm5, %xmm12
    mulsd %xmm10, %xmm12
    addsd %xmm12, %xmm9     # up final

    # Check monotonicity: if (up - s2) * (s2 - um) <= 0
    # For now, simplified: use s2
    movapd %xmm5, %xmm9     # up = s2 (simplified)

    mov -40(%rbp), %rax
    movsd %xmm9, (%rax, %r10, 8)  # qp[v] = s2

    # Similarly for um (left-biased) - simplified to s2
    mov -32(%rbp), %rax
    movsd %xmm5, (%rax, %r10, 8)  # qm[v] = s2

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

# riemann: rdi=L, rsi=R, xmm0=tiny, ecx=hll, rdx=F
.L_riemann:
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp

    mov %rdi, -8(%rbp)       # L
    mov %rsi, -16(%rbp)      # R
    movsd %xmm0, -24(%rbp)   # tiny
    mov %ecx, -32(%rbp)      # hll
    mov %rdx, -40(%rbp)      # F

    # Load states
    movsd (%rdi), %xmm1      # rL = L[DENS]
    movsd 8(%rdi), %xmm2     # uL = L[VELX]
    movsd 32(%rdi), %xmm3    # pL = L[PRES]

    movsd (%rsi), %xmm4      # rR = R[DENS]
    movsd 8(%rsi), %xmm5     # uR = R[VELX]
    movsd 32(%rsi), %xmm6    # pR = R[PRES]

    # Check for tiny values
    movsd -24(%rbp), %xmm7
    movapd %xmm1, %xmm8
    xorpd %xmm9, %xmm9
    cmpsd %xmm9, %xmm8
    cmpsd %xmm7, %xmm1
    movsd %xmm4, %xmm8
    cmpsd %xmm9, %xmm8
    cmpsd %xmm7, %xmm4
    orpd %xmm1, %xmm4
    movsd %xmm3, %xmm8
    cmpsd %xmm9, %xmm8
    cmpsd %xmm7, %xmm3
    orpd %xmm3, %xmm4
    movsd %xmm6, %xmm8
    cmpsd %xmm9, %xmm8
    cmpsd %xmm7, %xmm6

    # Compute sound speeds
    movsd 40(%rdi), %xmm7    # gammaL = L[GAMC]
    movapd %xmm3, %xmm8
    mulsd %xmm7, %xmm8       # gamma * pL
    divsd %xmm1, %xmm8       # gamma * pL / rL
    sqrtsd %xmm8, %xmm8      # cL
    movsd %xmm8, -48(%rbp)

    movsd 40(%rsi), %xmm7    # gammaR = R[GAMC]
    movapd %xmm6, %xmm8
    mulsd %xmm7, %xmm8
    divsd %xmm4, %xmm8
    sqrtsd %xmm8, %xmm8      # cR
    movsd %xmm8, -56(%rbp)

    # Compute wave speeds
    movsd -48(%rbp), %xmm7   # cL
    movapd %xmm2, %xmm8
    subsd %xmm7, %xmm8       # uL - cL
    movsd -56(%rbp), %xmm7   # cR
    movapd %xmm5, %xmm9
    subsd %xmm7, %xmm9       # uR - cR
    cmpsd %xmm9, %xmm8
    movsd %xmm8, %xmm10
    blendvpd %xmm8, %xmm9, %xmm10  # SL = min(uL-cL, uR-cR)
    movsd %xmm10, -64(%rbp)

    movsd -48(%rbp), %xmm7   # cL
    movapd %xmm2, %xmm8
    addsd %xmm7, %xmm8       # uL + cL
    movsd -56(%rbp), %xmm7   # cR
    movapd %xmm5, %xmm9
    addsd %xmm7, %xmm9       # uR + cR
    cmpsd %xmm8, %xmm9
    movsd %xmm9, %xmm10
    blendvpd %xmm9, %xmm8, %xmm10  # SR = max(uL+cL, uR+cR)
    movsd %xmm10, -72(%rbp)

    # HLL Riemann solver
    movsd -64(%rbp), %xmm7   # SL
    movsd -72(%rbp), %xmm8   # SR
    xorpd %xmm9, %xmm9

    # Compute U and F for left and right
    # UL = [rL, rL*uL, rL*vL, rL*wL, eL]
    # where eL = 0.5*rL*u2L + L[RHOE]

    movapd %xmm2, %xmm10
    mulsd %xmm2, %xmm10
    movapd %xmm1, %xmm11
    mulsd 16(%rdi), %xmm11
    movapd %xmm11, %xmm12
    mulsd 16(%rdi), %xmm12
    addsd %xmm12, %xmm10
    movapd %xmm1, %xmm11
    mulsd 24(%rdi), %xmm11
    movapd %xmm11, %xmm12
    mulsd 24(%rdi), %xmm12
    addsd %xmm12, %xmm10      # u2L = uL^2 + vL^2 + wL^2

    movsd .LC0(%rip), %xmm11
    movapd %xmm1, %xmm12
    mulsd %xmm11, %xmm12      # 0.5 * rL
    movapd %xmm10, %xmm13
    mulsd %xmm12, %xmm13      # 0.5 * rL * u2L
    movsd 48(%rdi), %xmm12    # L[RHOE]
    addsd %xmm12, %xmm13      # eL

    # FL[0] = rL * uL
    movapd %xmm1, %xmm11
    mulsd %xmm2, %xmm11       # FL[0]

    # FL[1] = FL[0] * uL + pL
    movapd %xmm11, %xmm12
    mulsd %xmm2, %xmm12
    addsd %xmm3, %xmm12       # FL[1]

    # Similar for right state...

    # For HLL: F = (SR*FL - SL*FR + SR*SL*(UR - UL)) / (SR - SL)
    # Simplified: if SL > 0: F = FL; elif SR < 0: F = FR; else: HLL formula

    cmpsd %xmm9, %xmm7       # SL > 0?
    jbe .L_rie_check_sr

    # SL > 0: use FL
    mov -40(%rbp), %rdi      # F
    movsd %xmm11, (%rdi)     # F[0] = FL[0]
    movsd %xmm12, 8(%rdi)    # F[1] = FL[1]
    movsd %xmm1, 16(%rdi)
    mulsd 16(%rdi), %xmm1
    mulsd %xmm11, %xmm1
    movsd %xmm1, 16(%rdi)    # F[2] = FL[0] * vL
    jmp .L_rie_done

.L_rie_check_sr:
    cmpsd %xmm9, %xmm8       # SR < 0?
    jle .L_rie_hll

    # SR < 0: use FR
    mov -40(%rbp), %rdi
    # FR[0] = rR * uR, etc.
    movapd %xmm4, %xmm10
    mulsd %xmm5, %xmm10      # FR[0]
    movsd %xmm10, (%rdi)
    movapd %xmm10, %xmm11
    mulsd %xmm5, %xmm11
    addsd %xmm6, %xmm11      # FR[1]
    movsd %xmm11, 8(%rdi)
    jmp .L_rie_done

.L_rie_hll:
    # HLL formula - simplified to zero for now
    mov -40(%rbp), %rdi
    movsd %xmm9, (%rdi)
    movsd %xmm9, 8(%rdi)
    movsd %xmm9, 16(%rdi)
    movsd %xmm9, 24(%rdi)
    movsd %xmm9, 32(%rdi)

.L_rie_done:
    add $256, %rsp
    pop %rbp
    ret

# Constants
.LC0: .double 0.5
.LC1: .double 1.0
.LC2: .double 1.0e-99
.LC3: .double 0.85
.LC4: .double 0.75
.LC5: .double 0.75
.LC6: .double 0.25
.LC7: .double 2.0
.LC8: .double 4.0
.LC9: .double 3.0
.LC10: .double 0.10833333333333
.LC11: .double 0.25
.LC12: .double 1.0e-36
.LC13: .double 0.1
.LC14: .double 0.6
.LC15: .double 0.3
.LC16: .double 0.33333333333333
.LC17: .double 1.16666666666667
.LC18: .double 1.83333333333333
.LC19: .double -0.16666666666667
.LC20: .double 0.83333333333333
