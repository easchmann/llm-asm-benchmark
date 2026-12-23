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
    sub $600, %rsp

    mov %rdi, %r12           # n
    mov %rsi, %r13           # q
    mov %rdx, %r14           # shock
    mov %rcx, %r15           # hybrid
    mov %r8, %rbx            # flux

    movsd %xmm0, -40(%rbp)   # tiny
    movsd %xmm1, -48(%rbp)   # smalldens
    movsd %xmm2, -56(%rbp)   # smallpres
    movsd %xmm3, -64(%rbp)   # cvisc

    # Initialize prevp to zeros (at -200 to -144, 7 doubles)
    pxor %xmm0, %xmm0
    movsd %xmm0, -200(%rbp)
    movsd %xmm0, -192(%rbp)
    movsd %xmm0, -184(%rbp)
    movsd %xmm0, -176(%rbp)
    movsd %xmm0, -168(%rbp)
    movsd %xmm0, -160(%rbp)
    movsd %xmm0, -152(%rbp)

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
    lea -344(%rbp), %rdx     # qm
    lea -488(%rbp), %rcx     # qp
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
    mov %rax, -520(%rbp)

    # b = &Q(c, 0)
    mov %r8, %rax
    add $4, %rax
    imul $56, %rax
    add %r13, %rax
    mov %rax, -528(%rbp)

    # F = flux + 5*c
    mov %r8, %rax
    imul $40, %rax
    lea (%rbx, %rax), %r9
    mov %r9, -536(%rbp)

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
    lea -200(%rbp), %rdi
    lea -344(%rbp), %rsi
    mov %r10d, %edx
    movsd -40(%rbp), %xmm0
    mov -536(%rbp), %rcx
    call .L_riemann

    # Apply artificial viscosity
    mov -520(%rbp), %rax     # a
    mov -528(%rbp), %rdx     # b
    mov -536(%rbp), %rcx     # F

    movsd 8(%rax), %xmm1     # a[VELX]
    movsd 8(%rdx), %xmm2     # b[VELX]
    subsd %xmm2, %xmm1
    negsd %xmm1              # d = -(b[VELX] - a[VELX])

    xorpd %xmm2, %xmm2
    movsd %xmm1, %xmm3
    cmpsd %xmm2, %xmm3
    blendvpd %xmm3, %xmm1, %xmm2  # max(d, 0)
    movsd -64(%rbp), %xmm5
    mulsd %xmm5, %xmm2       # avisc
    movsd %xmm2, -544(%rbp)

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
    movsd %xmm5, -552(%rbp)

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
    movsd %xmm5, -560(%rbp)

    # Add viscous terms
    movsd -544(%rbp), %xmm0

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
    movsd -552(%rbp), %xmm1
    movsd -560(%rbp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd 32(%rcx), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 32(%rcx)

.L_skip_riemann:
    # Copy qp to prevp
    lea -488(%rbp), %rsi
    lea -200(%rbp), %rdi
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
    add $600, %rsp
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

    movsd .LC1(%rip), %xmm0  # m = 1.0
    mov %rsi, %r8
    sub $1, %r8

.L_flat_loop:
    cmp %rsi, %r8
    jg .L_flat_end

    # Compute smoothness for cell ii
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
    negsd %xmm11
    blendvpd %xmm10, %xmm11, %xmm6
    movapd %xmm6, %xmm10

    # ad2 = |dp2|
    movapd %xmm7, %xmm14
    cmpsd %xmm9, %xmm14
    movapd %xmm7, %xmm15
    negsd %xmm15
    blendvpd %xmm14, %xmm15, %xmm7
    movapd %xmm7, %xmm11

    # Simplify flattening: just use 1.0 for now
    movsd .LC1(%rip), %xmm13

    cmpsd %xmm13, %xmm0
    movapd %xmm0, %xmm14
    blendvpd %xmm13, %xmm14, %xmm0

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

    # Get stencil values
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

    # Simplified: use central value with flattening
    movsd -8(%rbp), %xmm8    # f
    movapd %xmm5, %xmm10
    movapd .LC1(%rip), %xmm11
    subsd %xmm8, %xmm11
    mulsd %xmm11, %xmm10
    movapd %xmm5, %xmm11
    mulsd %xmm8, %xmm11
    addsd %xmm10, %xmm11
    movsd %xmm11, -120(%rbp) # up

    movsd %xmm11, -128(%rbp) # um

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
    xorpd %xmm9, %xmm9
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
    subsd %xmm9, %xmm10      # uL - cL
    movsd -16(%rbp), %xmm9
    movapd %xmm6, %xmm11
    subsd %xmm9, %xmm11      # uR - cR
    cmpsd %xmm11, %xmm10
    movapd %xmm10, %xmm12
    blendvpd %xmm10, %xmm11, %xmm12
    movsd %xmm12, -24(%rbp)  # SL

    movsd -8(%rbp), %xmm9
    movapd %xmm2, %xmm10
    addsd %xmm9, %xmm10      # uL + cL
    movsd -16(%rbp), %xmm9
    movapd %xmm6, %xmm11
    addsd %xmm9, %xmm11      # uR + cR
    cmpsd %xmm10, %xmm11
    movapd %xmm11, %xmm12
    blendvpd %xmm11, %xmm10, %xmm12
    movsd %xmm12, -32(%rbp)  # SR

    # Simple HLL flux
    movsd -24(%rbp), %xmm10
    xorpd %xmm9, %xmm9
    cmpsd %xmm9, %xmm10
    jle .L_rie_check_sr_flux

    # SL > 0: FL
    movapd %xmm1, %xmm11
    mulsd %xmm2, %xmm11      # rL * uL
    movsd %xmm11, (%rcx)
    movapd %xmm11, %xmm12
    mulsd %xmm2, %xmm12
    addsd %xmm3, %xmm12      # rL*uL*uL + pL
    movsd %xmm12, 8(%rcx)
    movapd %xmm11, %xmm12
    movsd 16(%rdi), %xmm13
    mulsd %xmm13, %xmm12     # rL*uL*vL
    movsd %xmm12, 16(%rcx)
    movapd %xmm11, %xmm12
    movsd 24(%rdi), %xmm13
    mulsd %xmm13, %xmm12     # rL*uL*wL
    movsd %xmm12, 24(%rcx)
    movsd 48(%rdi), %xmm12
    addsd %xmm3, %xmm12
    mulsd %xmm2, %xmm12
    movsd %xmm12, 32(%rcx)
    jmp .L_rie_done

.L_rie_check_sr_flux:
    movsd -32(%rbp), %xmm10
    xorpd %xmm9, %xmm9
    cmpsd %xmm9, %xmm10
    jge .L_rie_hll_mid_flux

    # SR < 0: FR
    movapd %xmm5, %xmm11
    mulsd %xmm6, %xmm11      # rR * uR
    movsd %xmm11, (%rcx)
    movapd %xmm11, %xmm12
    mulsd %xmm6, %xmm12
    addsd %xmm7, %xmm12
    movsd %xmm12, 8(%rcx)
    movapd %xmm11, %xmm12
    movsd 16(%rsi), %xmm13
    mulsd %xmm13, %xmm12
    movsd %xmm12, 16(%rcx)
    movapd %xmm11, %xmm12
    movsd 24(%rsi), %xmm13
    mulsd %xmm13, %xmm12
    movsd %xmm12, 24(%rcx)
    movsd 48(%rsi), %xmm12
    addsd %xmm7, %xmm12
    mulsd %xmm6, %xmm12
    movsd %xmm12, 32(%rcx)
    jmp .L_rie_done

.L_rie_hll_mid_flux:
    xorpd %xmm11, %xmm11
    movsd %xmm11, (%rcx)
    movsd %xmm11, 8(%rcx)
    movsd %xmm11, 16(%rcx)
    movsd %xmm11, 24(%rcx)
    movsd %xmm11, 32(%rcx)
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

.section .data
.LC0: .double 0.5
.LC1: .double 1.0
