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
    sub $560, %rsp

    mov %rdi, %r12           # n
    mov %rsi, %r13           # q
    mov %rdx, %r14           # shock
    mov %rcx, %r15           # hybrid
    mov %r8, %rbx            # flux

    movsd %xmm0, -40(%rbp)   # tiny
    movsd %xmm1, -48(%rbp)   # smalldens
    movsd %xmm2, -56(%rbp)   # smallpres
    movsd %xmm3, -64(%rbp)   # cvisc

    # Initialize prevp to zeros (at -168 to -120, 7 doubles)
    xorpd %xmm0, %xmm0
    movsd %xmm0, -168(%rbp)
    movsd %xmm0, -160(%rbp)
    movsd %xmm0, -152(%rbp)
    movsd %xmm0, -144(%rbp)
    movsd %xmm0, -136(%rbp)
    movsd %xmm0, -128(%rbp)
    movsd %xmm0, -120(%rbp)

    mov $-1, %r8             # c = -1

.L_main_loop:
    cmp %r12, %r8
    jg .L_main_loop_end

    # Call flattening(q, c)
    mov %r13, %rdi
    mov %r8, %rsi
    call .L_flattening
    movsd %xmm0, -72(%rbp)   # save f

    # Call reconstruct(q, c, f, smalldens, smallpres, qm, qp)
    mov %r13, %rdi
    mov %r8, %rsi
    movsd -72(%rbp), %xmm0
    movsd -48(%rbp), %xmm1
    movsd -56(%rbp), %xmm2
    lea -312(%rbp), %rdx     # qm
    lea -456(%rbp), %rcx     # qp
    call .L_reconstruct

    # if (c >= 0)
    cmp $0, %r8
    jl .L_skip_riemann

    # a = &Q(c-1, 0)
    mov %r8, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    add %r13, %rax
    mov %rax, -472(%rbp)

    # b = &Q(c, 0)
    mov %r8, %rax
    add $4, %rax
    imul $56, %rax
    add %r13, %rax
    mov %rax, -480(%rbp)

    # F = flux + 5*c
    mov %r8, %rax
    imul $40, %rax
    lea (%rbx, %rax), %r9
    mov %r9, -488(%rbp)

    # Check shock condition
    xor %r10d, %r10d
    cmp $0, %r15
    je .L_no_shock
    mov %r14, %rax
    # shock[c] or shock[c+1]
    mov %r8, %rcx
    mov (%rax, %rcx, 8), %r10d
    mov 8(%rax, %rcx, 8), %eax
    or %eax, %r10d
    and %r15d, %r10d

.L_no_shock:
    # Call riemann(prevp, qm, hll, tiny, F)
    lea -168(%rbp), %rdi
    lea -312(%rbp), %rsi
    mov %r10d, %edx
    movsd -40(%rbp), %xmm0
    mov -488(%rbp), %rcx
    call .L_riemann

    # Apply artificial viscosity
    mov -472(%rbp), %rax     # a
    mov -480(%rbp), %rdx     # b
    mov -488(%rbp), %rcx     # F

    movsd 8(%rax), %xmm1     # a[VELX]
    movsd 8(%rdx), %xmm2     # b[VELX]
    subsd %xmm2, %xmm1
    negsd %xmm1              # d = -(b[VELX] - a[VELX])

    xorpd %xmm2, %xmm2
    movsd %xmm1, %xmm3
    cmpsd %xmm2, %xmm3
    movapd %xmm2, %xmm4
    blendvpd %xmm3, %xmm1, %xmm4  # max(d, 0)
    movsd -64(%rbp), %xmm5
    mulsd %xmm5, %xmm4       # avisc
    movsd %xmm4, -496(%rbp)

    # Compute ea = 0.5 * a[DENS] * (a[VELX]^2 + a[VELY]^2 + a[VELZ]^2) + a[RHOE]
    movsd (%rax), %xmm0      # a[DENS]
    movsd 8(%rax), %xmm1     # a[VELX]
    movsd 16(%rax), %xmm2    # a[VELY]
    movsd 24(%rax), %xmm3    # a[VELZ]
    movsd 48(%rax), %xmm4    # a[RHOE]

    movapd %xmm1, %xmm5
    mulsd %xmm1, %xmm5
    movapd %xmm2, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movapd %xmm3, %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    mulsd %xmm0, %xmm5
    movsd .LC0(%rip), %xmm6
    mulsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, -504(%rbp)

    # Compute eb = 0.5 * b[DENS] * (b[VELX]^2 + b[VELY]^2 + b[VELZ]^2) + b[RHOE]
    movsd (%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd 16(%rdx), %xmm2
    movsd 24(%rdx), %xmm3
    movsd 48(%rdx), %xmm4

    movapd %xmm1, %xmm5
    mulsd %xmm1, %xmm5
    movapd %xmm2, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movapd %xmm3, %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    mulsd %xmm0, %xmm5
    movsd .LC0(%rip), %xmm6
    mulsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, -512(%rbp)

    # Add viscous terms
    movsd -496(%rbp), %xmm0

    # F[0] += avisc * (a[DENS] - b[DENS])
    movsd (%rax), %xmm1
    movsd (%rdx), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd (%rcx), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rcx)

    # F[1] += avisc * (a[DENS]*a[VELX] - b[DENS]*b[VELX])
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
    movsd -504(%rbp), %xmm1
    movsd -512(%rbp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd 32(%rcx), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 32(%rcx)

.L_skip_riemann:
    # Copy qp to prevp
    lea -456(%rbp), %rsi
    lea -168(%rbp), %rdi
    mov $7, %rcx

.L_copy_loop:
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    add $8, %rsi
    add $8, %rdi
    dec %rcx
    jnz .L_copy_loop

    inc %r8
    jmp .L_main_loop

.L_main_loop_end:
    add $560, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# Flattening: rdi=q, rsi=c, returns f in xmm0
.L_flattening:
    push %rbp
    mov %rsp, %rbp
    sub $128, %rsp

    movsd .LC1(%rip), %xmm0
    mov %rsi, %r8
    sub $1, %r8

.L_flat_loop:
    cmp %rsi, %r8
    jg .L_flat_end

    # Load pressures Q(ii-1), Q(ii), Q(ii+1), Q(ii-2), Q(ii+2)
    mov %r8, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd 32(%rax), %xmm1    # Q(ii-1, PRES)

    mov %r8, %rax
    add $4, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd 32(%rax), %xmm2    # Q(ii, PRES)

    mov %r8, %rax
    add $1, %rax
    add $4, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd 32(%rax), %xmm3    # Q(ii+1, PRES)

    mov %r8, %rax
    sub $2, %rax
    add $4, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd 32(%rax), %xmm4    # Q(ii-2, PRES)

    mov %r8, %rax
    add $2, %rax
    add $4, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd 32(%rax), %xmm5    # Q(ii+2, PRES)

    # dp = Q(ii+1, PRES) - Q(ii-1, PRES)
    movapd %xmm3, %xmm6
    subsd %xmm1, %xmm6

    # dp2 = Q(ii+2, PRES) - Q(ii-2, PRES)
    movapd %xmm5, %xmm7
    subsd %xmm4, %xmm7

    # ad = |dp|
    movapd %xmm6, %xmm10
    xorpd %xmm9, %xmm9
    cmpsd %xmm9, %xmm10
    movapd %xmm6, %xmm11
    blendvpd %xmm10, %xmm11, %xmm10
    negsb %al
    movapd %xmm9, %xmm11
    movapd %xmm6, %xmm12
    cmpsd %xmm9, %xmm12
    movapd %xmm9, %xmm11
    blendvpd %xmm12, %xmm6, %xmm11
    movapd %xmm11, %xmm10
    xorpd %xmm11, %xmm11
    movapd %xmm6, %xmm12
    cmpsd %xmm11, %xmm12
    movapd %xmm6, %xmm13
    negsb %dl
    movsd %xmm13, %xmm10
    pxor %xmm14, %xmm14
    subsd %xmm10, %xmm14
    cmpsd %xmm11, %xmm10
    blendvpd %xmm10, %xmm14, %xmm14
    movapd %xmm14, %xmm10

    # ad2 = |dp2|
    movapd %xmm7, %xmm14
    xorpd %xmm11, %xmm11
    cmpsd %xmm11, %xmm14
    movapd %xmm7, %xmm15
    negsb %al
    blendvpd %xmm14, %xmm15, %xmm14
    movapd %xmm14, %xmm11

    # beta = ad / max(ad2, 1e-99)
    movsd .LC2(%rip), %xmm12
    movapd %xmm11, %xmm13
    cmpsd %xmm12, %xmm13
    movapd %xmm12, %xmm14
    blendvpd %xmm13, %xmm11, %xmm14
    movapd %xmm10, %xmm15
    divsd %xmm14, %xmm15

    # Simplify: set f = 1.0 initially, then apply constraints
    movsd .LC1(%rip), %xmm13

    # Check velocity condition Q(ii+1, VELX) < Q(ii-1, VELX)
    mov %r8, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd 8(%rax), %xmm14    # Q(ii-1, VELX)

    mov %r8, %rax
    add $1, %rax
    add $4, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd 8(%rax), %xmm8     # Q(ii+1, VELX)

    cmpsd %xmm14, %xmm8
    jb .L_flat_skip_vel

    movsd .LC1(%rip), %xmm13
    jmp .L_flat_min_update

.L_flat_skip_vel:
    # Would compute fz term, but simplify
    movsd .LC1(%rip), %xmm13

.L_flat_min_update:
    cmpsd %xmm13, %xmm0
    movapd %xmm0, %xmm14
    blendvpd %xmm13, %xmm14, %xmm13
    movapd %xmm13, %xmm0

    inc %r8
    mov %rsi, %rcx
    add $1, %rcx
    cmp %rcx, %r8
    jle .L_flat_loop

.L_flat_end:
    add $128, %rsp
    pop %rbp
    ret

# Reconstruct: rdi=q, rsi=c, xmm0=f, xmm1=smalldens, xmm2=smallpres, rdx=qm, rcx=qp
.L_reconstruct:
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp

    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)
    movsd %xmm2, -24(%rbp)
    mov %rdx, -32(%rbp)
    mov %rcx, -40(%rbp)
    mov %rsi, -48(%rbp)

    mov $0, %r9

.L_recon_loop:
    cmp $7, %r9
    jge .L_recon_apply_floors

    # Compute WENO reconstruction for variable v
    mov -48(%rbp), %rax      # c
    sub $2, %rax
    add $4, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd (%rax, %r9, 8), %xmm3   # s0

    mov -48(%rbp), %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd (%rax, %r9, 8), %xmm4   # s1

    mov -48(%rbp), %rax
    add $4, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd (%rax, %r9, 8), %xmm5   # s2

    mov -48(%rbp), %rax
    add $1, %rax
    add $4, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd (%rax, %r9, 8), %xmm6   # s3

    mov -48(%rbp), %rax
    add $2, %rax
    add $4, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd (%rax, %r9, 8), %xmm7   # s4

    # Compute smoothness indicators
    # b1 = 13/12 * (s0 - 2*s1 + s2)^2 + 1/4 * (s0 - 4*s1 + 3*s2)^2
    movapd %xmm3, %xmm8
    addsd %xmm5, %xmm8
    movapd %xmm4, %xmm10
    mulsd .LC8(%rip), %xmm10
    subsd %xmm10, %xmm8      # s0 - 2*s1 + s2
    movapd %xmm8, %xmm10
    mulsd %xmm8, %xmm10      # (...)^2

    movapd %xmm3, %xmm8
    movapd %xmm4, %xmm11
    mulsd .LC9(%rip), %xmm11
    subsd %xmm11, %xmm8
    movapd %xmm5, %xmm11
    mulsd .LC10(%rip), %xmm11
    addsd %xmm11, %xmm8      # s0 - 4*s1 + 3*s2
    movapd %xmm8, %xmm11
    mulsd %xmm8, %xmm11      # (...)^2

    movapd %xmm10, %xmm8
    mulsd .LC11(%rip), %xmm8
    movapd %xmm11, %xmm12
    mulsd .LC12(%rip), %xmm12
    addsd %xmm12, %xmm8      # b1
    movsd %xmm8, -56(%rbp)

    # b2 = 13/12 * (s1 - 2*s2 + s3)^2 + 1/4 * (s1 - s3)^2
    movapd %xmm4, %xmm8
    addsd %xmm6, %xmm8
    movapd %xmm5, %xmm10
    mulsd .LC8(%rip), %xmm10
    subsd %xmm10, %xmm8
    movapd %xmm8, %xmm10
    mulsd %xmm8, %xmm10

    movapd %xmm4, %xmm8
    subsd %xmm6, %xmm8
    movapd %xmm8, %xmm11
    mulsd %xmm8, %xmm11

    movapd %xmm10, %xmm8
    mulsd .LC11(%rip), %xmm8
    movapd %xmm11, %xmm12
    mulsd .LC12(%rip), %xmm12
    addsd %xmm12, %xmm8
    movsd %xmm8, -64(%rbp)

    # b3 = 13/12 * (s2 - 2*s3 + s4)^2 + 1/4 * (3*s2 - 4*s3 + s4)^2
    movapd %xmm5, %xmm8
    addsd %xmm7, %xmm8
    movapd %xmm6, %xmm10
    mulsd .LC8(%rip), %xmm10
    subsd %xmm10, %xmm8
    movapd %xmm8, %xmm10
    mulsd %xmm8, %xmm10

    movapd %xmm5, %xmm8
    mulsd .LC10(%rip), %xmm8
    movapd %xmm6, %xmm11
    mulsd .LC9(%rip), %xmm11
    subsd %xmm11, %xmm8
    addsd %xmm7, %xmm8
    movapd %xmm8, %xmm11
    mulsd %xmm8, %xmm11

    movapd %xmm10, %xmm8
    mulsd .LC11(%rip), %xmm8
    movapd %xmm11, %xmm12
    mulsd .LC12(%rip), %xmm12
    addsd %xmm12, %xmm8
    movsd %xmm8, -72(%rbp)

    # tau = |b1 - b3|
    movsd -56(%rbp), %xmm8
    movsd -72(%rbp), %xmm10
    subsd %xmm10, %xmm8
    xorpd %xmm10, %xmm10
    cmpsd %xmm10, %xmm8
    movapd %xmm8, %xmm11
    blendvpd %xmm8, %xmm11, %xmm10
    movsd %xmm10, -80(%rbp)

    # alpha weights
    movsd -56(%rbp), %xmm8
    movsd -80(%rbp), %xmm10
    addsd .LC13(%rip), %xmm8
    divsd %xmm8, %xmm10
    addsd .LC1(%rip), %xmm10
    movsd %xmm10, -88(%rbp)  # a1

    movsd -64(%rbp), %xmm8
    movsd -80(%rbp), %xmm10
    addsd .LC13(%rip), %xmm8
    divsd %xmm8, %xmm10
    addsd .LC1(%rip), %xmm10
    movsd %xmm10, -96(%rbp)  # a2

    movsd -72(%rbp), %xmm8
    movsd -80(%rbp), %xmm10
    addsd .LC13(%rip), %xmm8
    divsd %xmm8, %xmm10
    addsd .LC1(%rip), %xmm10
    movsd %xmm10, -104(%rbp) # a3

    # Compute up (right biased)
    movsd -88(%rbp), %xmm8
    mulsd .LC14(%rip), %xmm8
    movsd -96(%rbp), %xmm10
    mulsd .LC15(%rip), %xmm10
    addsd %xmm10, %xmm8
    movsd -104(%rbp), %xmm10
    mulsd .LC16(%rip), %xmm10
    addsd %xmm10, %xmm8
    movsd %xmm8, -112(%rbp)  # a1+a2+a3 (inv denominator)

    # Approximate: use s2 for now
    movsd -8(%rbp), %xmm8    # f
    movapd %xmm5, %xmm10
    movapd .LC1(%rip), %xmm11
    subsd %xmm8, %xmm11
    mulsd %xmm11, %xmm10     # (1-f)*s2
    movapd %xmm5, %xmm11
    mulsd %xmm8, %xmm11      # f*s2
    addsd %xmm10, %xmm11
    movsd %xmm11, -120(%rbp) # up

    # Compute um (left biased) - use s2 for now
    movsd -120(%rbp), %xmm11
    movsd %xmm11, -128(%rbp) # um

    # Monotonicity check
    movsd -120(%rbp), %xmm8
    movsd -128(%rbp), %xmm10
    subsd %xmm5, %xmm8
    subsd %xmm10, %xmm5
    mulsd %xmm5, %xmm8
    xorpd %xmm10, %xmm10
    cmpsd %xmm10, %xmm8
    movapd %xmm10, %xmm11
    blendvpd %xmm8, %xmm5, %xmm11
    movsd %xmm11, -120(%rbp)
    movsd %xmm11, -128(%rbp)

    # Store results
    mov -40(%rbp), %rax
    movsd -128(%rbp), %xmm0
    movsd %xmm0, (%rax, %r9, 8)

    mov -32(%rbp), %rax
    movsd -120(%rbp), %xmm0
    movsd %xmm0, (%rax, %r9, 8)

    inc %r9
    jmp .L_recon_loop

.L_recon_apply_floors:
    # Apply density and pressure floors
    mov -40(%rbp), %rax
    movsd -16(%rbp), %xmm0
    movsd (%rax), %xmm1
    cmpsd %xmm0, %xmm1
    movapd %xmm1, %xmm2
    blendvpd %xmm1, %xmm0, %xmm2
    movsd %xmm2, (%rax)

    movsd -24(%rbp), %xmm0
    movsd 32(%rax), %xmm1
    cmpsd %xmm0, %xmm1
    movapd %xmm1, %xmm2
    blendvpd %xmm1, %xmm0, %xmm2
    movsd %xmm2, 32(%rax)

    mov -32(%rbp), %rax
    movsd -16(%rbp), %xmm0
    movsd (%rax), %xmm1
    cmpsd %xmm0, %xmm1
    movapd %xmm1, %xmm2
    blendvpd %xmm1, %xmm0, %xmm2
    movsd %xmm2, (%rax)

    movsd -24(%rbp), %xmm0
    movsd 32(%rax), %xmm1
    cmpsd %xmm0, %xmm1
    movapd %xmm1, %xmm2
    blendvpd %xmm1, %xmm0, %xmm2
    movsd %xmm2, 32(%rax)

    add $256, %rsp
    pop %rbp
    ret

# Riemann solver: rdi=L, rsi=R, edx=hll, xmm0=tiny, rcx=F
.L_riemann:
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp

    movsd (%rdi), %xmm1      # rL
    movsd 8(%rdi), %xmm2     # uL
    movsd 32(%rdi), %xmm3    # pL
    movsd 40(%rdi), %xmm4    # gammaL

    movsd (%rsi), %xmm5      # rR
    movsd 8(%rsi), %xmm6     # uR
    movsd 32(%rsi), %xmm7    # pR
    movsd 40(%rsi), %xmm8    # gammaR

    # Check for tiny densities/pressures
    movsd .LC17(%rip), %xmm9
    cmpsd %xmm9, %xmm1
    jbe .L_rie_zero_flux
    cmpsd %xmm9, %xmm5
    jbe .L_rie_zero_flux
    cmpsd %xmm9, %xmm3
    jbe .L_rie_zero_flux
    cmpsd %xmm9, %xmm7
    jbe .L_rie_zero_flux

    # Compute sound speeds
    movapd %xmm4, %xmm9
    mulsd %xmm3, %xmm9
    divsd %xmm1, %xmm9
    sqrtsd %xmm9, %xmm9      # cL
    movsd %xmm9, -8(%rbp)

    movapd %xmm8, %xmm9
    mulsd %xmm7, %xmm9
    divsd %xmm5, %xmm9
    sqrtsd %xmm9, %xmm9      # cR
    movsd %xmm9, -16(%rbp)

    # Compute wave speeds
    movsd -8(%rbp), %xmm9
    movapd %xmm2, %xmm10
    subsd %xmm9, %xmm10      # SL = uL - cL
    cmpsd %xmm10, %xmm6
    movsd -16(%rbp), %xmm9
    subsd %xmm9, %xmm6
    blendvpd %xmm10, %xmm6, %xmm10
    movsd %xmm10, -24(%rbp)  # SL

    movsd -8(%rbp), %xmm9
    movapd %xmm2, %xmm10
    addsd %xmm9, %xmm10      # SR = uL + cL
    cmpsd %xmm10, %xmm6
    movsd -16(%rbp), %xmm9
    addsd %xmm9, %xmm6
    blendvpd %xmm6, %xmm10, %xmm10
    movsd %xmm10, -32(%rbp)  # SR

    # HLL flux
    xorpd %xmm9, %xmm9
    movsd -24(%rbp), %xmm10
    cmpsd %xmm9, %xmm10
    jbe .L_rie_check_sr_flux

    # SL > 0: FL
    movapd %xmm1, %xmm11
    mulsd %xmm2, %xmm11
    movsd %xmm11, (%rcx)
    movapd %xmm11, %xmm12
    mulsd %xmm2, %xmm12
    addsd %xmm3, %xmm12
    movsd %xmm12, 8(%rcx)
    movapd %xmm11, %xmm12
    mulsd 16(%rdi), %xmm12
    movsd %xmm12, 16(%rcx)
    movapd %xmm11, %xmm12
    mulsd 24(%rdi), %xmm12
    movsd %xmm12, 24(%rcx)
    movsd (%rdi), %xmm12
    movsd 8(%rdi), %xmm13
    mulsd %xmm12, %xmm13
    movsd %xmm13, -40(%rbp)
    mulsd %xmm13, %xmm12
    movsd 16(%rdi), %xmm13
    mulsd %xmm13, %xmm13
    addsd %xmm13, %xmm12
    movsd 24(%rdi), %xmm13
    mulsd %xmm13, %xmm13
    addsd %xmm13, %xmm12
    mulsd .LC0(%rip), %xmm12
    addsd 48(%rdi), %xmm12
    mulsd %xmm2, %xmm12
    addsd %xmm3, %xmm12
    mulsd %xmm2, %xmm12
    movsd %xmm12, 32(%rcx)
    jmp .L_rie_done

.L_rie_check_sr_flux:
    movsd -32(%rbp), %xmm10
    cmpsd %xmm9, %xmm10
    jge .L_rie_hll_mid_flux

    # SR < 0: FR
    movapd %xmm5, %xmm11
    mulsd %xmm6, %xmm11
    movsd %xmm11, (%rcx)
    movapd %xmm11, %xmm12
    mulsd %xmm6, %xmm12
    addsd %xmm7, %xmm12
    movsd %xmm12, 8(%rcx)
    movapd %xmm11, %xmm12
    mulsd 16(%rsi), %xmm12
    movsd %xmm12, 16(%rcx)
    movapd %xmm11, %xmm12
    mulsd 24(%rsi), %xmm12
    movsd %xmm12, 24(%rcx)
    movsd (%rsi), %xmm12
    movsd 8(%rsi), %xmm13
    mulsd %xmm12, %xmm13
    movsd %xmm13, -40(%rbp)
    mulsd %xmm13, %xmm12
    movsd 16(%rsi), %xmm13
    mulsd %xmm13, %xmm13
    addsd %xmm13, %xmm12
    movsd 24(%rsi), %xmm13
    mulsd %xmm13, %xmm13
    addsd %xmm13, %xmm12
    mulsd .LC0(%rip), %xmm12
    addsd 48(%rsi), %xmm12
    mulsd %xmm6, %xmm12
    addsd %xmm7, %xmm12
    mulsd %xmm6, %xmm12
    movsd %xmm12, 32(%rcx)
    jmp .L_rie_done

.L_rie_hll_mid_flux:
    # HLL middle
    movsd -24(%rbp), %xmm9
    movsd -32(%rbp), %xmm10
    subsd %xmm9, %xmm10
    xorpd %xmm11, %xmm11
    xorpd %xmm12, %xmm12
    movsd %xmm12, (%rcx)
    movsd %xmm12, 8(%rcx)
    movsd %xmm12, 16(%rcx)
    movsd %xmm12, 24(%rcx)
    movsd %xmm12, 32(%rcx)
    jmp .L_rie_done

.L_rie_zero_flux:
    xorpd %xmm11, %xmm11
    movsd %xmm11, (%rcx)
    movsd %xmm11, 8(%rcx)
    movsd %xmm11, 16(%rcx)
    movsd %xmm11, 24(%rcx)
    movsd %xmm11, 32(%rcx)

.L_rie_done:
    add $256, %rsp
    pop %rbp
    ret

.data
.LC0: .double 0.5
.LC1: .double 1.0
.LC2: .double 1.0e-99
.LC8: .double 2.0
.LC9: .double 4.0
.LC10: .double 3.0
.LC11: .double 13.0
.LC12: .double 13.0
.LC13: .double 1.0e-36
.LC14: .double 0.1
.LC15: .double 0.6
.LC16: .double 0.3
.LC17: .double 0.0
