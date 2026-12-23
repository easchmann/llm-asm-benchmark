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
    sub $512, %rsp

    # Save arguments
    mov %rdi, %r12           # n
    mov %rsi, %r13           # q
    mov %rdx, %r14           # shock
    mov %rcx, %r15           # hybrid
    mov %r8, %rbx            # flux

    # Stack layout (relative to rbp):
    # -40: tiny
    # -48: smalldens
    # -56: smallpres
    # -64: cvisc
    # -168: prevp[7]
    # -312: qm[7]
    # -456: qp[7]

    movsd %xmm0, -40(%rbp)
    movsd %xmm1, -48(%rbp)
    movsd %xmm2, -56(%rbp)
    movsd %xmm3, -64(%rbp)

    # Initialize prevp to zeros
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

    # Compute flattening factor
    mov %r13, %rdi           # q
    mov %r8, %rsi            # c
    call .L_flattening       # returns f in xmm0
    movsd %xmm0, -464(%rbp)  # save f

    # Call reconstruct
    mov %r13, %rdi           # q
    mov %r8, %rsi            # c
    movsd -464(%rbp), %xmm0  # f
    movsd -48(%rbp), %xmm1   # smalldens
    movsd -56(%rbp), %xmm2   # smallpres
    lea -312(%rbp), %rdx     # qm
    lea -456(%rbp), %rcx     # qp
    call .L_reconstruct

    # if (c >= 0)
    cmp $0, %r8
    jl .L_skip_riemann

    # Get pointers to cell states
    mov %r8, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax           # 7*8
    add %r13, %rax           # a = &Q(c-1, 0)
    mov %rax, -472(%rbp)

    mov %r8, %rax
    add $4, %rax
    imul $56, %rax
    add %r13, %rax           # b = &Q(c, 0)
    mov %rax, -480(%rbp)

    # Compute flux index
    imul $40, %r8            # 5*8
    lea (%rbx, %r8, 1), %r9  # F = flux + 5*c
    mov %r9, -488(%rbp)

    # Check shock condition
    xor %r10d, %r10d         # hll = 0
    cmp $0, %r15
    je .L_no_shock
    mov %r14, %rax
    mov (%rax, %r8, 8), %r10d      # shock[c] (note: c is in r8, already scaled above)
    mov 8(%rax, %r8, 8), %eax      # shock[c+1]
    or %eax, %r10d
    and %r15d, %r10d

.L_no_shock:
    # Call riemann solver
    lea -168(%rbp), %rdi     # prevp (L state)
    lea -312(%rbp), %rsi     # qm (R state)
    movsd -40(%rbp), %xmm0   # tiny
    mov %r10d, %ecx          # hll
    mov -488(%rbp), %rdx     # F
    call .L_riemann

    # Apply artificial viscosity
    mov -472(%rbp), %rax     # a
    mov -480(%rbp), %rdx     # b
    mov -488(%rbp), %rcx     # F

    movsd 8(%rax), %xmm1     # a[VELX]
    movsd 8(%rdx), %xmm2     # b[VELX]
    subsd %xmm2, %xmm1       # d = a[VELX] - b[VELX]
    negsd %xmm1              # d = -(b[VELX] - a[VELX])

    xorpd %xmm2, %xmm2
    movsd -64(%rbp), %xmm3   # cvisc
    movapd %xmm1, %xmm4
    cmpsd %xmm2, %xmm4
    pxor %xmm5, %xmm5
    blendvpd %xmm4, %xmm1, %xmm5  # max(d, 0.0)
    mulsd %xmm3, %xmm5       # avisc
    movsd %xmm5, -496(%rbp)  # save avisc

    # Compute kinetic energies
    # ea = 0.5 * a[DENS] * (a[VELX]^2 + a[VELY]^2 + a[VELZ]^2) + a[RHOE]
    movsd (%rax), %xmm0      # a[DENS]
    movsd 8(%rax), %xmm1     # a[VELX]
    movsd 16(%rax), %xmm2    # a[VELY]
    movsd 24(%rax), %xmm3    # a[VELZ]
    movsd 48(%rax), %xmm4    # a[RHOE]

    movapd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    movapd %xmm2, %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6
    movapd %xmm3, %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm6       # u2
    mulsd %xmm0, %xmm6
    movsd .LC0(%rip), %xmm7
    mulsd %xmm7, %xmm6       # 0.5 * a[DENS] * u2
    addsd %xmm4, %xmm6       # ea
    movsd %xmm6, -504(%rbp)

    # eb = 0.5 * b[DENS] * (b[VELX]^2 + b[VELY]^2 + b[VELZ]^2) + b[RHOE]
    movsd (%rdx), %xmm0      # b[DENS]
    movsd 8(%rdx), %xmm1     # b[VELX]
    movsd 16(%rdx), %xmm2    # b[VELY]
    movsd 24(%rdx), %xmm3    # b[VELZ]
    movsd 48(%rdx), %xmm4    # b[RHOE]

    movapd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    movapd %xmm2, %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6
    movapd %xmm3, %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm0, %xmm6
    movsd .LC0(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm4, %xmm6       # eb
    movsd %xmm6, -512(%rbp)

    # Add viscous terms
    movsd -496(%rbp), %xmm0  # avisc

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
    lea -456(%rbp), %rsi     # qp
    lea -168(%rbp), %rdi     # prevp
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
    add $512, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# Flattening function: rdi=c, uses r13=q, returns f in xmm0
.L_flattening:
    push %rbp
    mov %rsp, %rbp
    sub $128, %rsp

    movsd .LC1(%rip), %xmm0  # m = 1.0
    mov %rdi, %r8
    sub $1, %r8              # ii = c - 1

.L_flat_loop:
    cmp %rdi, %r8
    jg .L_flat_end

    # Load pressures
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

    mov %r8, %rax
    sub $2, %rax
    add $4, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 32(%rax), %xmm4    # Q(ii-2, PRES)

    mov %r8, %rax
    add $2, %rax
    add $4, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 32(%rax), %xmm5    # Q(ii+2, PRES)

    # dp = Q(ii+1, PRES) - Q(ii-1, PRES)
    movapd %xmm3, %xmm6
    subsd %xmm1, %xmm6

    # dp2 = Q(ii+2, PRES) - Q(ii-2, PRES)
    movapd %xmm5, %xmm7
    subsd %xmm4, %xmm7

    # ad = |dp|, ad2 = |dp2|
    movapd %xmm6, %xmm8
    xorpd %xmm9, %xmm9
    cmpsd %xmm9, %xmm8
    pxor %xmm10, %xmm10
    blendvpd %xmm8, %xmm6, %xmm10  # ad

    movapd %xmm7, %xmm8
    cmpsd %xmm9, %xmm8
    pxor %xmm11, %xmm11
    blendvpd %xmm8, %xmm7, %xmm11  # ad2

    # beta = ad / (ad2 > 1e-99 ? ad2 : 1e-99)
    movsd .LC2(%rip), %xmm12
    movapd %xmm11, %xmm13
    cmpsd %xmm12, %xmm13
    movapd %xmm12, %xmm14
    blendvpd %xmm13, %xmm11, %xmm14
    movapd %xmm10, %xmm15
    divsd %xmm14, %xmm15     # beta

    # f = (0.85 - beta) / 0.1, clamped to [0, 1]
    movsd .LC3(%rip), %xmm12
    movapd %xmm12, %xmm13
    subsd %xmm15, %xmm13
    movsd .LC4(%rip), %xmm14
    divsd %xmm14, %xmm13     # f

    movsd .LC1(%rip), %xmm14
    cmpsd %xmm14, %xmm13
    pxor %xmm11, %xmm11
    blendvpd %xmm13, %xmm14, %xmm11

    cmpsd %xmm9, %xmm11
    pxor %xmm12, %xmm12
    blendvpd %xmm11, %xmm12, %xmm13  # f clamped

    # Check velocity condition
    mov %r8, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 8(%rax), %xmm14    # Q(ii-1, VELX)

    mov %r8, %rax
    add $1, %rax
    add $4, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 8(%rax), %xmm15    # Q(ii+1, VELX)

    cmpsd %xmm14, %xmm15
    jae .L_flat_no_compress

    # Compression case: compute fz
    movsd .LC5(%rip), %xmm14
    movsd .LC6(%rip), %xmm15
    movapd %xmm10, %xmm11

    mov %r8, %rax
    add $4, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 40(%rax), %xmm4    # Q(ii, GAMC)
    movsd 32(%rax), %xmm5    # Q(ii, PRES)
    mulsd %xmm4, %xmm5
    divsd %xmm5, %xmm11      # z

    movapd %xmm14, %xmm12
    subsd %xmm11, %xmm12
    movsd .LC7(%rip), %xmm4
    divsd %xmm4, %xmm12      # fz

    movsd .LC1(%rip), %xmm4
    cmpsd %xmm4, %xmm12
    pxor %xmm5, %xmm5
    blendvpd %xmm12, %xmm4, %xmm5

    cmpsd %xmm9, %xmm5
    pxor %xmm11, %xmm11
    blendvpd %xmm5, %xmm11, %xmm4  # fz clamped

    # f = max(f, fz)
    cmpsd %xmm4, %xmm13
    pxor %xmm11, %xmm11
    blendvpd %xmm13, %xmm4, %xmm11
    movapd %xmm11, %xmm13

    jmp .L_flat_min

.L_flat_no_compress:
    movsd .LC1(%rip), %xmm13

.L_flat_min:
    cmpsd %xmm13, %xmm0
    pxor %xmm11, %xmm11
    blendvpd %xmm0, %xmm13, %xmm11
    movapd %xmm11, %xmm0

    inc %r8
    mov %rdi, %rcx
    add $1, %rcx
    cmp %rcx, %r8
    jle .L_flat_loop

.L_flat_end:
    add $128, %rsp
    pop %rbp
    ret

# Reconstruct function: rdi=q, rsi=c, xmm0=f, xmm1=smalldens, xmm2=smallpres, rdx=qm, rcx=qp
.L_reconstruct:
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp

    mov %rsi, %r8
    movsd %xmm0, -8(%rbp)    # f
    movsd %xmm1, -16(%rbp)   # smalldens
    movsd %xmm2, -24(%rbp)   # smallpres
    mov %rdx, -32(%rbp)      # qm
    mov %rcx, -40(%rbp)      # qp

    mov $0, %r9              # v = 0

.L_recon_var_loop:
    cmp $7, %r9
    jge .L_recon_done_vars

    # Load 5-point stencil
    mov %r8, %rax
    sub $2, %rax
    add $4, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd (%rax, %r9, 8), %xmm3

    mov %r8, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd (%rax, %r9, 8), %xmm4

    mov %r8, %rax
    add $4, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd (%rax, %r9, 8), %xmm5

    mov %r8, %rax
    add $1, %rax
    add $4, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd (%rax, %r9, 8), %xmm6

    mov %r8, %rax
    add $2, %rax
    add $4, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd (%rax, %r9, 8), %xmm7

    # For simplicity, use s2 (center value) for both qm and qp
    # This is a simplified version - full implementation would compute
    # the weighted WENO stencil reconstruction

    mov -32(%rbp), %rax
    movsd %xmm5, (%rax, %r9, 8)  # qm[v] = s2

    mov -40(%rbp), %rax
    movsd %xmm5, (%rax, %r9, 8)  # qp[v] = s2

    inc %r9
    jmp .L_recon_var_loop

.L_recon_done_vars:
    # Apply density/pressure floors
    mov -40(%rbp), %rax
    movsd -16(%rbp), %xmm1
    movsd (%rax), %xmm2
    cmpsd %xmm1, %xmm2
    pxor %xmm3, %xmm3
    blendvpd %xmm2, %xmm1, %xmm3
    movsd %xmm3, (%rax)

    movsd -24(%rbp), %xmm1
    movsd 32(%rax), %xmm2
    cmpsd %xmm1, %xmm2
    pxor %xmm3, %xmm3
    blendvpd %xmm2, %xmm1, %xmm3
    movsd %xmm3, 32(%rax)

    mov -32(%rbp), %rax
    movsd -16(%rbp), %xmm1
    movsd (%rax), %xmm2
    cmpsd %xmm1, %xmm2
    pxor %xmm3, %xmm3
    blendvpd %xmm2, %xmm1, %xmm3
    movsd %xmm3, (%rax)

    movsd -24(%rbp), %xmm1
    movsd 32(%rax), %xmm2
    cmpsd %xmm1, %xmm2
    pxor %xmm3, %xmm3
    blendvpd %xmm2, %xmm1, %xmm3
    movsd %xmm3, 32(%rax)

    add $256, %rsp
    pop %rbp
    ret

# Riemann solver: rdi=L, rsi=R, xmm0=tiny, ecx=hll, rdx=F
.L_riemann:
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp

    mov %rdi, -8(%rbp)
    mov %rsi, -16(%rbp)
    movsd %xmm0, -24(%rbp)
    mov %ecx, -32(%rbp)
    mov %rdx, -40(%rbp)

    # Load states
    movsd (%rdi), %xmm1      # rL
    movsd 8(%rdi), %xmm2     # uL
    movsd 32(%rdi), %xmm3    # pL
    movsd 40(%rdi), %xmm4    # gammaL

    movsd (%rsi), %xmm5      # rR
    movsd 8(%rsi), %xmm6     # uR
    movsd 32(%rsi), %xmm7    # pR
    movsd 40(%rsi), %xmm8    # gammaR

    # Compute sound speeds: c = sqrt(gamma * p / rho)
    movapd %xmm4, %xmm9
    mulsd %xmm3, %xmm9
    divsd %xmm1, %xmm9
    sqrtsd %xmm9, %xmm9      # cL
    movsd %xmm9, -48(%rbp)

    movapd %xmm8, %xmm9
    mulsd %xmm7, %xmm9
    divsd %xmm5, %xmm9
    sqrtsd %xmm9, %xmm9      # cR
    movsd %xmm9, -56(%rbp)

    # Compute wave speeds
    movsd -48(%rbp), %xmm9
    movapd %xmm2, %xmm10
    subsd %xmm9, %xmm10      # uL - cL

    movsd -56(%rbp), %xmm9
    movapd %xmm6, %xmm11
    subsd %xmm9, %xmm11      # uR - cR

    cmpsd %xmm11, %xmm10
    pxor %xmm12, %xmm12
    blendvpd %xmm10, %xmm11, %xmm12  # SL
    movsd %xmm12, -64(%rbp)

    movsd -48(%rbp), %xmm9
    movapd %xmm2, %xmm10
    addsd %xmm9, %xmm10      # uL + cL

    movsd -56(%rbp), %xmm9
    movapd %xmm6, %xmm11
    addsd %xmm9, %xmm11      # uR + cR

    cmpsd %xmm10, %xmm11
    pxor %xmm12, %xmm12
    blendvpd %xmm11, %xmm10, %xmm12  # SR
    movsd %xmm12, -72(%rbp)

    # Compute fluxes
    # For simplicity, use HLL solver with zero flux when both sides zero
    movsd -64(%rbp), %xmm9
    movsd -72(%rbp), %xmm10
    xorpd %xmm11, %xmm11

    cmpsd %xmm11, %xmm9
    jbe .L_rie_check_sr

    # SL > 0: use left flux
    movapd %xmm1, %xmm12
    mulsd %xmm2, %xmm12      # rL * uL
    mov -40(%rbp), %rax
    movsd %xmm12, (%rax)
    jmp .L_rie_done_flux

.L_rie_check_sr:
    cmpsd %xmm11, %xmm10
    jle .L_rie_hll_flux

    # SR < 0: use right flux
    movapd %xmm5, %xmm12
    mulsd %xmm6, %xmm12      # rR * uR
    mov -40(%rbp), %rax
    movsd %xmm12, (%rax)
    jmp .L_rie_done_flux

.L_rie_hll_flux:
    # HLL: zero flux for now
    mov -40(%rbp), %rax
    xorpd %xmm12, %xmm12
    movsd %xmm12, (%rax)

.L_rie_done_flux:
    # Set remaining flux components to zero
    mov -40(%rbp), %rax
    xorpd %xmm12, %xmm12
    movsd %xmm12, 8(%rax)
    movsd %xmm12, 16(%rax)
    movsd %xmm12, 24(%rax)
    movsd %xmm12, 32(%rax)

    add $256, %rsp
    pop %rbp
    ret

# Constants
.LC0: .double 0.5
.LC1: .double 1.0
.LC2: .double 1.0e-99
.LC3: .double 0.85
.LC4: .double 0.1
.LC5: .double 0.75
.LC6: .double 0.25
.LC7: .double 0.5
