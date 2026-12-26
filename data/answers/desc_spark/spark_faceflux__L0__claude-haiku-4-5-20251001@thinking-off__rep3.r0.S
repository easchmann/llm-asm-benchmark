.globl spark_faceflux
spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $256, %rsp
    
    mov %rdi, %r12                  # n
    mov %rsi, %r13                  # q
    mov %rdx, %r14                  # shock
    mov %rcx, %r15                  # hybrid
    movsd %xmm0, -8(%rbp)           # tiny
    movsd %xmm1, -16(%rbp)          # smalldens
    movsd %xmm2, -24(%rbp)          # smallpres
    movsd %xmm3, -32(%rbp)          # cvisc
    mov %r8, %rbx                   # flux
    
    # Initialize prevp array on stack at -96(%rbp)
    lea -96(%rbp), %rax
    mov %rax, -40(%rbp)             # prevp ptr
    
    # Loop: for c = -1 to n
    mov $-1, %r10                   # c
    
.Lloop_c:
    cmp %r12, %r10
    jg .Lloop_end
    
    # Call flattening(q, c) -> returns in %xmm0
    mov %r13, %rdi
    mov %r10, %rsi
    call .Lflattening
    movsd %xmm0, -48(%rbp)          # save flattening result
    
    # Call reconstruct(q, c, f, smalldens, smallpres, qm, qp)
    mov %r13, %rdi
    mov %r10, %rsi
    movsd -48(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    movsd -24(%rbp), %xmm2
    lea -112(%rbp), %rdx            # qm
    lea -176(%rbp), %rcx            # qp
    call .Lreconstruct
    
    # if (c >= 0)
    cmp $0, %r10
    jl .Lskip_riemann
    
    # Calculate a = &Q(c-1, 0) = q + 7*(c-1+4)*8 = q + 7*(c+3)*8
    lea 0(%r13), %rax
    mov %r10, %r11
    add $3, %r11
    imul $56, %r11
    add %r11, %rax                  # a pointer
    mov %rax, -56(%rbp)
    
    # Calculate b = &Q(c, 0) = q + 7*(c+4)*8
    lea 0(%r13), %rax
    mov %r10, %r11
    add $4, %r11
    imul $56, %r11
    add %r11, %rax                  # b pointer
    mov %rax, -64(%rbp)
    
    # Calculate F = flux + 5*c
    mov %r10, %r11
    imul $40, %r11
    add %rbx, %r11
    mov %r11, -72(%rbp)             # F pointer
    
    # Call riemann(prevp, qm, hybrid && (shock[c] || shock[c+1]), tiny, F)
    mov -40(%rbp), %rdi             # prevp
    lea -112(%rbp), %rsi            # qm
    
    # Check hll condition
    xor %edx, %edx
    cmp $0, %r15
    je .Lhll_skip
    
    mov %r10, %r11
    add $1, %r11                    # c+1
    mov (%r14, %r11, 8), %r9
    or (%r14, %r10, 8), %r9
    test %r9, %r9
    setnz %dl
    
.Lhll_skip:
    movsd -8(%rbp), %xmm0           # tiny
    mov -72(%rbp), %rcx             # F
    call .Lriemann
    
    # Calculate viscosity terms
    mov -56(%rbp), %rax             # a
    mov -64(%rbp), %rbx             # b
    
    movsd 8(%rbx), %xmm0            # b[VELX]
    movsd 8(%rax), %xmm1            # a[VELX]
    subsd %xmm0, %xmm1
    neg %xmm1                       # d = -(b[VELX] - a[VELX])
    
    xorpd %xmm2, %xmm2
    maxsd %xmm1, %xmm2              # max(d, 0)
    
    movsd -32(%rbp), %xmm3          # cvisc
    mulsd %xmm3, %xmm2              # avisc = cvisc * max(d, 0)
    
    # F[0] += avisc * (a[DENS] - b[DENS])
    movsd 0(%rax), %xmm0            # a[DENS]
    movsd 0(%rbx), %xmm1            # b[DENS]
    subsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mov -72(%rbp), %r11
    addsd 0(%r11), %xmm0
    movsd %xmm0, 0(%r11)
    
    # F[1] += avisc * (a[DENS]*a[VELX] - b[DENS]*b[VELX])
    movsd 0(%rax), %xmm0            # a[DENS]
    movsd 8(%rax), %xmm1            # a[VELX]
    mulsd %xmm0, %xmm1
    movsd 0(%rbx), %xmm3            # b[DENS]
    movsd 8(%rbx), %xmm4            # b[VELX]
    mulsd %xmm3, %xmm4
    subsd %xmm4, %xmm1
    mulsd %xmm2, %xmm1
    addsd 8(%r11), %xmm1
    movsd %xmm1, 8(%r11)
    
    # F[2] += avisc * (a[DENS]*a[VELY] - b[DENS]*b[VELY])
    movsd 0(%rax), %xmm0            # a[DENS]
    movsd 16(%rax), %xmm1           # a[VELY]
    mulsd %xmm0, %xmm1
    movsd 0(%rbx), %xmm3            # b[DENS]
    movsd 16(%rbx), %xmm4           # b[VELY]
    mulsd %xmm3, %xmm4
    subsd %xmm4, %xmm1
    mulsd %xmm2, %xmm1
    addsd 16(%r11), %xmm1
    movsd %xmm1, 16(%r11)
    
    # F[3] += avisc * (a[DENS]*a[VELZ] - b[DENS]*b[VELZ])
    movsd 0(%rax), %xmm0            # a[DENS]
    movsd 24(%rax), %xmm1           # a[VELZ]
    mulsd %xmm0, %xmm1
    movsd 0(%rbx), %xmm3            # b[DENS]
    movsd 24(%rbx), %xmm4           # b[VELZ]
    mulsd %xmm3, %xmm4
    subsd %xmm4, %xmm1
    mulsd %xmm2, %xmm1
    addsd 24(%r11), %xmm1
    movsd %xmm1, 24(%r11)
    
    # Calculate ea and eb
    movsd 0(%rax), %xmm0            # a[DENS]
    movsd 8(%rax), %xmm1            # a[VELX]
    movsd 16(%rax), %xmm3           # a[VELY]
    movsd 24(%rax), %xmm4           # a[VELZ]
    mulsd %xmm1, %xmm1              # VELX^2
    mulsd %xmm3, %xmm3              # VELY^2
    mulsd %xmm4, %xmm4              # VELZ^2
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    mulsd %xmm0, %xmm1              # DENS * (VX^2 + VY^2 + VZ^2)
    movsd $0.5, %xmm5
    mulsd %xmm5, %xmm1              # 0.5 * DENS * (VX^2 + VY^2 + VZ^2)
    movsd 48(%rax), %xmm6           # a[RHOE]
    addsd %xmm6, %xmm1              # ea
    movsd %xmm1, -80(%rbp)
    
    movsd 0(%rbx), %xmm0            # b[DENS]
    movsd 8(%rbx), %xmm1            # b[VELX]
    movsd 16(%rbx), %xmm3           # b[VELY]
    movsd 24(%rbx), %xmm4           # b[VELZ]
    mulsd %xmm1, %xmm1
    mulsd %xmm3, %xmm3
    mulsd %xmm4, %xmm4
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    mulsd %xmm0, %xmm1
    mulsd %xmm5, %xmm1
    movsd 48(%rbx), %xmm6           # b[RHOE]
    addsd %xmm6, %xmm1              # eb
    movsd %xmm1, -88(%rbp)
    
    # F[4] += avisc * (ea - eb)
    movsd -80(%rbp), %xmm0
    subsd -88(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    mov -72(%rbp), %r11
    addsd 32(%r11), %xmm0
    movsd %xmm0, 32(%r11)
    
.Lskip_riemann:
    # Copy qp to prevp
    lea -176(%rbp), %rax            # qp
    mov -40(%rbp), %rbx             # prevp
    xor %rcx, %rcx
.Lcopy_loop:
    cmp $7, %rcx
    jge .Lcopy_end
    movsd 0(%rax, %rcx, 8), %xmm0
    movsd %xmm0, 0(%rbx, %rcx, 8)
    inc %rcx
    jmp .Lcopy_loop
.Lcopy_end:
    
    inc %r10
    jmp .Lloop_c
    
.Lloop_end:
    add $256, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# Helper: flattening(q, i) -> result in %xmm0
.Lflattening:
    # %rdi = q, %rsi = i
    push %rbp
    mov %rsp, %rbp
    sub $128, %rsp
    
    movsd $1.0, %xmm0
    mov %rsi, -8(%rbp)              # i
    mov %rdi, -16(%rbp)             # q
    
    mov $-1, %rcx                   # ii loop counter
.Lflatten_ii_loop:
    cmp $2, %rcx
    jg .Lflatten_ii_end
    
    # dp = Q(ii+1, PRES) - Q(ii-1, PRES)
    mov %rcx, %rax
    add -8(%rbp), %rax
    add $1, %rax
    add $4, %rax                    # index for PRES (component 4)
    imul $56, %rax
    mov -16(%rbp), %rdx
    add %rdx, %rax
    movsd 0(%rax), %xmm1            # Q(ii+1, PRES)
    
    mov %rcx, %rax
    add -8(%rbp), %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    mov -16(%rbp), %rdx
    add %rdx, %rax
    movsd 0(%rax), %xmm2            # Q(ii-1, PRES)
    
    subsd %xmm2, %xmm1              # dp
    movsd %xmm1, -24(%rbp)
    
    # dp2 = Q(ii+2, PRES) - Q(ii-2, PRES)
    mov %rcx, %rax
    add -8(%rbp), %rax
    add $2, %rax
    add $4, %rax
    imul $56, %rax
    mov -16(%rbp), %rdx
    add %rdx, %rax
    movsd 0(%rax), %xmm1            # Q(ii+2, PRES)
    
    mov %rcx, %rax
    add -8(%rbp), %rax
    sub $2, %rax
    add $4, %rax
    imul $56, %rax
    mov -16(%rbp), %rdx
    add %rdx, %rax
    movsd 0(%rax), %xmm2            # Q(ii-2, PRES)
    
    subsd %xmm2, %xmm1              # dp2
    movsd %xmm1, -32(%rbp)
    
    # ad = abs(dp), ad2 = abs(dp2)
    movsd -24(%rbp), %xmm1
    xorpd %xmm2, %xmm2
    subsd %xmm1, %xmm2
    maxsd -24(%rbp), %xmm2          # ad
    movsd %xmm2, -40(%rbp)
    
    movsd -32(%rbp), %xmm1
    xorpd %xmm2, %xmm2
    subsd %xmm1, %xmm2
    maxsd -32(%rbp), %xmm2          # ad2
    movsd %xmm2, -48(%rbp)
    
    # beta = ad / (ad2 > 1e-99 ? ad2 : 1e-99)
    movsd $1e-99, %xmm1
    movsd -48(%rbp), %xmm2
    maxsd %xmm2, %xmm1
    movsd -40(%rbp), %xmm2
    divsd %xmm1, %xmm2              # beta
    movsd %xmm2, -56(%rbp)
    
    # z = ad / (gamma * p)
    mov %rcx, %rax
    add -8(%rbp), %rax
    add $5, %rax                    # GAMC
    imul $56, %rax
    mov -16(%rbp), %rdx
    add %rdx, %rax
    movsd 0(%rax), %xmm1            # gamma
    
    mov %rcx, %rax
    add -8(%rbp), %rax
    add $4, %rax                    # PRES
    imul $56, %rax
    mov -16(%rbp), %rdx
    add %rdx, %rax
    movsd 0(%rax), %xmm2            # p
    
    mulsd %xmm1, %xmm2
    movsd -40(%rbp), %xmm3
    divsd %xmm2, %xmm3              # z
    movsd %xmm3, -64(%rbp)
    
    # f = (0.85 - beta) / (0.85 - 0.75)
    movsd $0.85, %xmm1
    movsd -56(%rbp), %xmm2
    subsd %xmm2, %xmm1
    movsd $0.1, %xmm2
    divsd %xmm2, %xmm1              # f
    
    # clamp f to [0, 1]
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1
    movsd $1.0, %xmm2
    minsd %xmm2, %xmm1
    
    # Check if uL < uR
    mov %rcx, %rax
    add -8(%rbp), %rax
    add $1, %rax                    # VELX
    add $1, %rax
    imul $56, %rax
    mov -16(%rbp), %rdx
    add %rdx, %rax
    movsd 0(%rax), %xmm2            # Q(ii+1, VELX)
    
    mov %rcx, %rax
    add -8(%rbp), %rax
    add $1, %rax
    sub $1, %rax
    imul $56, %rax
    mov -16(%rbp), %rdx
    add %rdx, %rax
    movsd 0(%rax), %xmm3            # Q(ii-1, VELX)
    
    ucomisd %xmm3, %xmm2
    jae .Lflatten_no_compression
    
    # fz = (0.75 - z) / (0.75 - 0.25)
    movsd $0.75, %xmm2
    movsd -64(%rbp), %xmm3
    subsd %xmm3, %xmm2
    movsd $0.5, %xmm3
    divsd %xmm3, %xmm2              # fz
    xorpd %xmm3, %xmm3
    maxsd %xmm3, %xmm2
    movsd $1.0, %xmm3
    minsd %xmm3, %xmm2
    maxsd %xmm2, %xmm1              # f = max(f, fz)
    jmp .Lflatten_compression_done
    
.Lflatten_no_compression:
    movsd $1.0, %xmm1
    
.Lflatten_compression_done:
    # m = min(m, f)
    movsd 0(%rbp), %xmm2
    minsd %xmm1, %xmm2
    movsd %xmm2, 0(%rbp)
    
    inc %rcx
    jmp .Lflatten_ii_loop
    
.Lflatten_ii_end:
    movsd 0(%rbp), %xmm0
    add $128, %rsp
    pop %rbp
    ret

# Helper: reconstruct
.Lreconstruct:
    # %rdi = q, %rsi = i, %xmm0 = f, %xmm1 = smalldens, %xmm2 = smallpres
    # %rdx = qm, %rcx = qp
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp
    
    mov %rdi, -8(%rbp)              # q
    mov %rsi, -16(%rbp)             # i
    movsd %xmm0, -24(%rbp)          # f
    movsd %xmm1, -32(%rbp)          # smalldens
    movsd %xmm2, -40(%rbp)          # smallpres
    mov %rdx, -48(%rbp)             # qm
    mov %rcx, -56(%rbp)             # qp
    
    xor %r10d, %r10d                # v loop
.Lrecon_v_loop:
    cmp $7, %r10d
    jge .Lrecon_v_end
    
    # Load s0-s4
    mov -16(%rbp), %r11
    mov %r11, %rax
    sub $2, %rax
    add $4, %rax
    imul $56, %rax
    mov -8(%rbp), %r12
    add %r12, %rax
    movsd 0(%rax, %r10, 8), %xmm0   # s0
    
    mov %r11, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    mov -8(%rbp), %r12
    add %r12, %rax
    movsd 0(%rax, %r10, 8), %xmm1   # s1
    
    mov %r11, %rax
    add $4, %rax
    imul $56, %rax
    mov -8(%rbp), %r12
    add %r12, %rax
    movsd 0(%rax, %r10, 8), %xmm2   # s2
    
    mov %r11, %rax
    add $1, %rax
    add $4, %rax
    imul $56, %rax
    mov -8(%rbp), %r12
    add %r12, %rax
    movsd 0(%rax, %r10, 8), %xmm3   # s3
    
    mov %r11, %rax
    add $2, %rax
    add $4, %rax
    imul $56, %rax
    mov -8(%rbp), %r12
    add %r12, %rax
    movsd 0(%rax, %r10, 8), %xmm4   # s4
    
    # Compute b1 smoothness indicator
    # t = s0 - 2*s1 + s2
    movsd %xmm0, %xmm5
    movsd $2.0, %xmm6
    mulsd %xmm6, %xmm1
    subsd %xmm1, %xmm5
    addsd %xmm2, %xmm5              # t
    
    # u = s0 - 4*s1 + 3*s2
    movsd %xmm0, %xmm6
    movsd $4.0, %xmm7
    movsd %xmm1, %xmm8
    mulsd %xmm7, %xmm8
    subsd %xmm8, %xmm6
    movsd $3.0, %xmm7
    movsd %xmm2, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm6              # u
    
    # b1 = 13/12 * t^2 + 1/4 * u^2
    movsd %xmm5, %xmm7
    mulsd %xmm5, %xmm7
    movsd $1.083333, %xmm8
    mulsd %xmm8, %xmm7
    movsd %xmm6, %xmm8
    mulsd %xmm6, %xmm8
    movsd $0.25, %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7              # b1
    movsd %xmm7, -64(%rbp)
    
    # Compute b2 smoothness indicator
    # t = s1 - 2*s2 + s3
    movsd %xmm1, %xmm5
    movsd $2.0, %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm3, %xmm5
    
    # u = s1 - s3
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    
    # b2 = 13/12 * t^2 + 1/4 * u^2
    movsd %xmm5, %xmm7
    mulsd %xmm5, %xmm7
    movsd $1.083333, %xmm8
    mulsd %xmm8, %xmm7
    movsd %xmm6, %xmm8
    mulsd %xmm6, %xmm8
    movsd $0.25, %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, -72(%rbp)          # b2
    
    # Compute b3 smoothness indicator
    # t = s2 - 2*s3 + s4
    movsd %xmm2, %xmm5
    movsd $2.0, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm4, %xmm5
    
    # u = 3*s2 - 4*s3 + s4
    movsd %xmm2, %xmm6
    movsd $3.0, %xmm7
    mulsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    movsd $4.0, %xmm8
    mulsd %xmm8, %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6
    
    # b3 = 13/12 * t^2 + 1/4 * u^2
    movsd %xmm5, %xmm7
    mulsd %xmm5, %xmm7
    movsd $1.083333, %xmm8
    mulsd %xmm8, %xmm7
    movsd %xmm6, %xmm8
    mulsd %xmm6, %xmm8
    movsd $0.25, %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, -80(%rbp)          # b3
    
    # tau = |b1 - b3|
    movsd -64(%rbp), %xmm5
    movsd -80(%rbp), %xmm6
    subsd %xmm6, %xmm5
    xorpd %xmm6, %xmm6
    subsd %xmm5, %xmm6
    maxsd %xmm5, %xmm6              # tau
    movsd %xmm6, -88(%rbp)
    
    # Normalize b values with tau
    # b1 = 1 + tau/(b1 + 1e-36)
    movsd -64(%rbp), %xmm5
    movsd $1e-36, %xmm6
    addsd %xmm6, %xmm5
    movsd -88(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd $1.0, %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, -64(%rbp)
    
    # b2 = 1 + tau/(b2 + 1e-36)
    movsd -72(%rbp), %xmm5
    movsd $1e-36, %xmm6
    addsd %xmm6, %xmm5
    movsd -88(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd $1.0, %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, -72(%rbp)
    
    # b3 = 1 + tau/(b3 + 1e-36)
    movsd -80(%rbp), %xmm5
    movsd $1e-36, %xmm6
    addsd %xmm6, %xmm5
    movsd -88(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd $1.0, %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, -80(%rbp)
    
    # Compute a1, a2, a3 and inv for qp
    # a1 = 0.1 * b1, a2 = 0.6 * b2, a3 = 0.3 * b3
    movsd -64(%rbp), %xmm5
    movsd $0.1, %xmm6
    mulsd %xmm6, %xmm5
    movsd -72(%rbp), %xmm6
    movsd $0.6, %xmm7
    mulsd %xmm7, %xmm6
    movsd -80(%rbp), %xmm7
    movsd $0.3, %xmm8
    mulsd %xmm8, %xmm7
    
    # inv = 1 / (a1 + a2 + a3)
    movsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    movsd $1.0, %xmm9
    divsd %xmm8, %xmm9              # inv for qp
    movsd %xmm9, -96(%rbp)
    
    # Compute up stencil sum
    # up = inv * a1 * (2/6 * s0 - 7/6 * s1 + 11/6 * s2)
    #    + inv * a2 * (-1/6 * s1 + 5/6 * s2 + 2/6 * s3)
    #    + inv * a3 * (2/6 * s2 + 5/6 * s3 - 1/6 * s4)
    
    movsd %xmm5, %xmm8              # a1
    movsd $0.333333, %xmm9
    mulsd %xmm9, %xmm8              # 2/6
    mulsd %xmm0, %xmm8
    movsd %xmm5, %xmm9
    movsd $-1.166667, %xmm10
    mulsd %xmm10, %xmm9
    mulsd %xmm1, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm5, %xmm9
    movsd $1.833333, %xmm10
    mulsd %xmm10, %xmm9
    mulsd %xmm2, %xmm9
    addsd %xmm9, %xmm8              # a1 sum
    movsd -96(%rbp), %xmm9
    mulsd %xmm9, %xmm8
    movsd %xmm8, -104(%rbp)
    
    movsd %xmm6, %xmm8              # a2
    movsd $-0.166667, %xmm9
    movsd %xmm1, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm10, %xmm8
    movsd %xmm6, %xmm9
    movsd $0.833333, %xmm10
    mulsd %xmm10, %xmm9
    mulsd %xmm2, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm6, %xmm9
    movsd $0.333333, %xmm10
    mulsd %xmm10, %xmm9
    mulsd %xmm3, %xmm9
    addsd %xmm9, %xmm8
    movsd -96(%rbp), %xmm9
    mulsd %xmm9, %xmm8
    addsd -104(%rbp), %xmm8
    
    movsd %xmm7, %xmm9              # a3
    movsd $0.333333, %xmm10
    mulsd %xmm10, %xmm9
    mulsd %xmm2, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm7, %xmm9
    movsd $0.833333, %xmm10
    mulsd %xmm10, %xmm9
    mulsd %xmm3, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm7, %xmm9
    movsd $-0.166667, %xmm10
    mulsd %xmm10, %xmm9
    mulsd %xmm4, %xmm9
    addsd %xmm9, %xmm8              # up
    
    # up = f * up + (1-f) * s2
    movsd -24(%rbp), %xmm9          # f
    mulsd %xmm9, %xmm8
    movsd $1.0, %xmm9
    movsd -24(%rbp), %xmm10
    subsd %xmm10, %xmm9
    movsd %xmm2, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm10, %xmm8
    movsd %xmm8, -112(%rbp)         # up
    
    # Compute a1, a2, a3 and inv for qm
    # a1 = 0.3 * b1, a2 = 0.6 * b2, a3 = 0.1 * b3
    movsd -64(%rbp), %xmm5
    movsd $0.3, %xmm6
    mulsd %xmm6, %xmm5
    movsd -72(%rbp), %xmm6
    movsd $0.6, %xmm7
    mulsd %xmm7, %xmm6
    movsd -80(%rbp), %xmm7
    movsd $0.1, %xmm8
    mulsd %xmm8, %xmm7
    
    # inv = 1 / (a1 + a2 + a3)
    movsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    movsd $1.0, %xmm9
    divsd %xmm8, %xmm9
    movsd %xmm9, -120(%rbp)
    
    # Compute um stencil sum
    movsd %xmm5, %xmm8              # a1
    movsd $-0.166667, %xmm9
    mulsd %xmm9, %xmm8
    mulsd %xmm0, %xmm8
    movsd %xmm5, %xmm9
    movsd $0.833333, %xmm10
    mulsd %xmm10, %xmm9
    mulsd %xmm1, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm5, %xmm9
    movsd $0.333333, %xmm10
    mulsd %xmm10, %xmm9
    mulsd %xmm2, %xmm9
    addsd %xmm9, %xmm8
    movsd -120(%rbp), %xmm9
    mulsd %xmm9, %xmm8
    movsd %xmm8, -128(%rbp)
    
    movsd %xmm6, %xmm8              # a2
    movsd $0.333333, %xmm9
    movsd %xmm1, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm10, %xmm8
    movsd %xmm6, %xmm9
    movsd $0.833333, %xmm10
    mulsd %xmm10, %xmm9
    mulsd %xmm2, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm6, %xmm9
    movsd $-0.166667, %xmm10
    mulsd %xmm10, %xmm9
    mulsd %xmm3, %xmm9
    addsd %xmm9, %xmm8
    movsd -120(%rbp), %xmm9
    mulsd %xmm9, %xmm8
    addsd -128(%rbp), %xmm8
    
    movsd %xmm7, %xmm9              # a3
    movsd $1.833333, %xmm10
    mulsd %xmm10, %xmm9
    mulsd %xmm2, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm7, %xmm9
    movsd $-1.166667, %xmm10
    mulsd %xmm10, %xmm9
    mulsd %xmm3, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm7, %xmm9
    movsd $0.333333, %xmm10
    mulsd %xmm10, %xmm9
    mulsd %xmm4, %xmm9
    addsd %xmm9, %xmm8              # um
    
    # um = f * um + (1-f) * s2
    movsd -24(%rbp), %xmm9
    mulsd %xmm9, %xmm8
    movsd $1.0, %xmm9
    movsd -24(%rbp), %xmm10
    subsd %xmm10, %xmm9
    movsd %xmm2, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm10, %xmm8
    movsd %xmm8, -136(%rbp)         # um
    
    # Check monotonicity
    movsd -112(%rbp), %xmm8         # up
    movsd -136(%rbp), %xmm9         # um
    subsd %xmm2, %xmm8              # up - s2
    subsd %xmm2, %xmm9              # um - s2
    mulsd %xmm9, %xmm8
    movsd $0.0, %xmm9
    ucomisd %xmm9, %xmm8
    ja .Lrecon_monotonic
    
    # Not monotonic, set to s2
    movsd %xmm2, -112(%rbp)
    movsd %xmm2, -136(%rbp)
    
.Lrecon_monotonic:
    # Store qp[v] and qm[v]
    mov -56(%rbp), %rax             # qp
    movsd -112(%rbp), %xmm8
    movsd %xmm8, 0(%rax, %r10, 8)
    
    mov -48(%rbp), %rax             # qm
    movsd -136(%rbp), %xmm8
    movsd %xmm8, 0(%rax, %r10, 8)
    
    inc %r10d
    jmp .Lrecon_v_loop
    
.Lrecon_v_end:
    # Apply density/pressure floor
    mov -56(%rbp), %rax             # qp
    movsd -32(%rbp), %xmm0          # smalldens
    movsd 0(%rax), %xmm1            # qp[DENS]
    maxsd %xmm0, %xmm1
    movsd %xmm1, 0(%rax)
    
    movsd -40(%rbp), %xmm0          # smallpres
    movsd 32(%rax), %xmm1           # qp[PRES]
    maxsd %xmm0, %xmm1
    movsd %xmm1, 32(%rax)
    
    mov -48(%rbp), %rax             # qm
    movsd -32(%rbp), %xmm0
    movsd 0(%rax), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, 0(%rax)
    
    movsd -40(%rbp), %xmm0
    movsd 32(%rax), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, 32(%rax)
    
    add $256, %rsp
    pop %rbp
    ret

# Helper: riemann(L, R, hll, tiny, F)
.Lriemann:
    # %rdi = L, %rsi = R, %edx = hll, %xmm0 = tiny, %rcx = F
    push %rbp
    mov %rsp, %rbp
    sub $384, %rsp
    
    mov %rdi, -8(%rbp)              # L
    mov %rsi, -16(%rbp)             # R
    mov %edx, -20(%rbp)             # hll
    movsd %xmm0, -32(%rbp)          # tiny
    mov %rcx, -40(%rbp)             # F
    
    # Load primitive variables
    movsd 0(%rdi), %xmm0            # rL
    movsd 8(%rdi), %xmm1            # uL
    movsd 32(%rdi), %xmm2           # pL
    movsd 0(%rsi), %xmm3            # rR
    movsd 8(%rsi), %xmm4            # uR
    movsd 32(%rsi), %xmm5           # pR
    
    movsd %xmm0, -48(%rbp)          # rL
    movsd %xmm1, -56(%rbp)          # uL
    movsd %xmm2, -64(%rbp)          # pL
    movsd %xmm3, -72(%rbp)          # rR
    movsd %xmm4, -80(%rbp)          # uR
    movsd %xmm5, -88(%rbp)          # pR
    
    # Check for tiny values
    movsd -32(%rbp), %xmm6          # tiny
    
    xor %eax, %eax
    
    movsd -48(%rbp), %xmm7
    xorpd %xmm8, %xmm8
    ucomisd %xmm8, %xmm7
    jbe .Lriemann_check_rL_tiny
    ucomisd %xmm6, %xmm7
    jae .Lriemann_check_rR_tiny
    mov $1, %eax
    
.Lriemann_check_rR_tiny:
    movsd -72(%rbp), %xmm7
    xorpd %xmm8, %xmm8
    ucomisd %xmm8, %xmm7
    jbe .Lriemann_check_pL_tiny
    ucomisd %xmm6, %xmm7
    jae .Lriemann_check_pL_tiny
    mov $1, %eax
    
.Lriemann_check_pL_tiny:
    movsd -64(%rbp), %xmm7
    xorpd %xmm8, %xmm8
    ucomisd %xmm8, %xmm7
    jbe .Lriemann_check_pR_tiny
    ucomisd %xmm6, %xmm7
    jae .Lriemann_check_pR_tiny
    mov $1, %eax
    
.Lriemann_check_pR_tiny:
    movsd -88(%rbp), %xmm7
    xorpd %xmm8, %xmm8
    ucomisd %xmm8, %xmm7
    jbe .Lriemann_tiny_zero
    ucomisd %xmm6, %xmm7
    jae .Lriemann_continue
    
.Lriemann_tiny_zero:
    mov $1, %eax
    
.Lriemann_continue:
    test %eax, %eax
    jz .Lriemann_not_tiny
    
    # Set all F to 0
    mov -40(%rbp), %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    jmp .Lriemann_end
    
.Lriemann_not_tiny:
    # Compute sound speeds
    # cL = sqrt(L[GAMC] * pL / rL)
    movsd 40(%rdi), %xmm0           # L[GAMC]
    movsd -64(%rbp), %xmm1          # pL
    mulsd %xmm0, %xmm1
    movsd -48(%rbp), %xmm2          # rL
    divsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm1             # cL
    movsd %xmm1, -96(%rbp)
    
    # cR = sqrt(R[GAMC] * pR / rR)
    movsd 40(%rsi), %xmm0           # R[GAMC]
    movsd -88(%rbp), %xmm1          # pR
    mulsd %xmm0, %xmm1
    movsd -72(%rbp), %xmm2          # rR
    divsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm1             # cR
    movsd %xmm1, -104(%rbp)
    
    # SL = min(uL - cL, uR - cR)
    movsd -56(%rbp), %xmm0          # uL
    movsd -96(%rbp), %xmm1          # cL
    subsd %xmm1, %xmm0              # uL - cL
    movsd -80(%rbp), %xmm1          # uR
    movsd -104(%rbp), %xmm2         # cR
    subsd %xmm2, %xmm1              # uR - cR
    movsd %xmm0, %xmm2
    minsd %xmm1, %xmm2
    movsd %xmm2, -112(%rbp)         # SL
    
    # SR = max(uL + cL, uR + cR)
    movsd -56(%rbp), %xmm0          # uL
    movsd -96(%rbp), %xmm1          # cL
    addsd %xmm1, %xmm0              # uL + cL
    movsd -80(%rbp), %xmm1          # uR
    movsd -104(%rbp), %xmm2         # cR
    addsd %xmm2, %xmm1              # uR + cR
    movsd %xmm0, %xmm2
    maxsd %xmm1, %xmm2
    movsd %xmm2, -120(%rbp)         # SR
    
    # Compute conserved variables and fluxes
    # UL
    movsd -48(%rbp), %xmm0          # rL
    movsd -56(%rbp), %xmm1          # uL
    movsd 16(%rdi), %xmm2           # L[VELY]
    movsd 24(%rdi), %xmm3           # L[VELZ]
    
    movsd %xmm0, -128(%rbp)         # UL[0] = rL
    movsd %xmm1, %xmm4
    mulsd %xmm0, %xmm4
    movsd %xmm4, -136(%rbp)         # UL[1] = rL * uL
    movsd %xmm2, %xmm4
    mulsd %xmm0, %xmm4
    movsd %xmm4, -144(%rbp)         # UL[2] = rL * vL
    movsd %xmm3, %xmm4
    mulsd %xmm0, %xmm4
    movsd %xmm4, -152(%rbp)         # UL[3] = rL * wL
    
    # u2L = uL^2 + vL^2 + wL^2
    movsd %xmm1, %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm2, %xmm5
    mulsd %xmm2, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm3, %xmm5
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm4              # u2L
    
    # UL[4] = 0.5 * rL * u2L + L[RHOE]
    movsd %xmm0, %xmm5
    movsd $0.5, %xmm6
    mulsd %xmm6, %xmm5
    mulsd %xmm4, %xmm5
    movsd 48(%rdi), %xmm6           # L[RHOE]
    addsd %xmm6, %xmm5
    movsd %xmm5, -160(%rbp)         # UL[4]
    
    # UR
    movsd -72(%rbp), %xmm0          # rR
    movsd -80(%rbp), %xmm1          # uR
    movsd 16(%rsi), %xmm2           # R[VELY]
    movsd 24(%rsi), %xmm3           # R[VELZ]
    
    movsd %xmm0, -168(%rbp)         # UR[0] = rR
    movsd %xmm1, %xmm4
    mulsd %xmm0, %xmm4
    movsd %xmm4, -176(%rbp)         # UR[1] = rR * uR
    movsd %xmm2, %xmm4
    mulsd %xmm0, %xmm4
    movsd %xmm4, -184(%rbp)         # UR[2] = rR * vR
    movsd %xmm3, %xmm4
    mulsd %xmm0, %xmm4
    movsd %xmm4, -192(%rbp)         # UR[3] = rR * wR
    
    # u2R = uR^2 + vR^2 + wR^2
    movsd %xmm1, %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm2, %xmm5
    mulsd %xmm2, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm3, %xmm5
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm4              # u2R
    
    # UR[4] = 0.5 * rR * u2R + R[RHOE]
    movsd %xmm0, %xmm5
    movsd $0.5, %xmm6
    mulsd %xmm6, %xmm5
    mulsd %xmm4, %xmm5
    movsd 48(%rsi), %xmm6           # R[RHOE]
    addsd %xmm6, %xmm5
    movsd %xmm5, -200(%rbp)         # UR[4]
    
    # FL
    movsd -48(%rbp), %xmm0          # rL
    movsd -56(%rbp), %xmm1          # uL
    movsd -64(%rbp), %xmm2          # pL
    movsd 16(%rdi), %xmm3           # L[VELY]
    movsd 24(%rdi), %xmm4           # L[VELZ]
    
    movsd %xmm1, %xmm5
    mulsd %xmm0, %xmm5              # rL * uL
    movsd %xmm5, -208(%rbp)         # FL[0]
    
    movsd %xmm5, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm2, %xmm6
    movsd %xmm6, -216(%rbp)         # FL[1] = rL*uL*uL + pL
    
    movsd %xmm5, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, -224(%rbp)         # FL[2] = rL*uL*vL
    
    movsd %xmm5, %xmm6
    mulsd %xmm4, %xmm6
    movsd %xmm6, -232(%rbp)         # FL[3] = rL*uL*wL
    
    # FL[4] = (UL[4] + pL) * uL
    movsd -160(%rbp), %xmm5         # UL[4]
    addsd %xmm2, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, -240(%rbp)         # FL[4]
    
    # FR
    movsd -72(%rbp), %xmm0          # rR
    movsd -80(%rbp), %xmm1          # uR
    movsd -88(%rbp), %xmm2          # pR
    movsd 16(%rsi), %xmm3           # R[VELY]
    movsd 24(%rsi), %xmm4           # R[VELZ]
    
    movsd %xmm1, %xmm5
    mulsd %xmm0, %xmm5              # rR * uR
    movsd %xmm5, -248(%rbp)         # FR[0]
    
    movsd %xmm5, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm2, %xmm6
    movsd %xmm6, -256(%rbp)         # FR[1] = rR*uR*uR + pR
    
    movsd %xmm5, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, -264(%rbp)         # FR[2] = rR*uR*vR
    
    movsd %xmm5, %xmm6
    mulsd %xmm4, %xmm6
    movsd %xmm6, -272(%rbp)         # FR[3] = rR*uR*wR
    
    # FR[4] = (UR[4] + pR) * uR
    movsd -200(%rbp), %xmm5         # UR[4]
    addsd %xmm2, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, -280(%rbp)         # FR[4]
    
    # Check HLL vs HLLC
    cmpl $0, -20(%rbp)
    je .Lriemann_hllc
    
    # HLL Riemann solver
    movsd -112(%rbp), %xmm0         # SL
    movsd -120(%rbp), %xmm1         # SR
    xorpd %xmm2, %xmm2
    
    ucomisd %xmm2, %xmm0
    ja .Lriemann_hll_SL_pos
    
    ucomisd %xmm2, %xmm1
    jb .Lriemann_hll_SR_neg
    
    # HLL middle region
    mov -40(%rbp), %rax             # F
    xor %ecx, %ecx
.Lriemann_hll_middle_loop:
    cmp $5, %ecx
    jge .Lriemann_hll_done
    
    movsd -208(%rcx, 8), %xmm2      # FL[v]
    movsd -248(%rcx, 8), %xmm3      # FR[v]
    movsd -112(%rbp), %xmm4         # SL
    movsd -120(%rbp), %xmm5         # SR
    
    movsd %xmm5, %xmm6
    mulsd %xmm2, %xmm6              # SR * FL
    
    movsd %xmm4, %xmm7
    mulsd %xmm3, %xmm7              # SL * FR
    subsd %xmm7, %xmm6
    
    movsd %xmm5, %xmm7
    mulsd %xmm4, %xmm7
    movsd -176(%rcx, 8), %xmm8      # UR[v]
    movsd -128(%rcx, 8), %xmm9      # UL[v]
    subsd %xmm9, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm6
    
    movsd %xmm5, %xmm7
    subsd %xmm4, %xmm7
    divsd %xmm7, %xmm6
    
    movsd %xmm6, 0(%rax, %rcx, 8)
    
    inc %ecx
    jmp .Lriemann_hll_middle_loop
    
.Lriemann_hll_SL_pos:
    # SL >= 0
    mov -40(%rbp), %rax
    xor %ecx, %ecx
.Lriemann_hll_SL_loop:
    cmp $5, %ecx
    jge .Lriemann_hll_done
    movsd -208(%rcx, 8), %xmm2      # FL[v]
    movsd %xmm2, 0(%rax, %rcx, 8)
    inc %ecx
    jmp .Lriemann_hll_SL_loop
    
.Lriemann_hll_SR_neg:
    # SR < 0
    mov -40(%rbp), %rax
    xor %ecx, %ecx
.Lriemann_hll_SR_loop:
    cmp $5, %ecx
    jge .Lriemann_hll_done
    movsd -248(%rcx, 8), %xmm2      # FR[v]
    movsd %xmm2, 0(%rax, %rcx, 8)
    inc %ecx
    jmp .Lriemann_hll_SR_loop
    
.Lriemann_hll_done:
    jmp .Lriemann_end
    
.Lriemann_hllc:
    # HLLC Riemann solver
    movsd -112(%rbp), %xmm0         # SL
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae .Lriemann_hllc_SL_pos
    
    # Compute qs
    movsd -72(%rbp), %xmm0          # rR
    movsd -80(%rbp), %xmm1          # uR
    movsd -120(%rbp), %xmm2         # SR
    subsd %xmm1, %xmm2              # SR - uR
    movsd -48(%rbp), %xmm3          # rL
    movsd -56(%rbp), %xmm4          # uL
    movsd -112(%rbp), %xmm5         # SL
    subsd %xmm4, %xmm5              # SL - uL
    
    mulsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2              # rR * uR * (SR - uR)
    
    mulsd %xmm3, %xmm5
    mulsd %xmm4, %xmm5              # rL * uL * (SL - uL)
    
    subsd %xmm5, %xmm2              # rR*uR*(SR-uR) - rL*uL*(SL-uL)
    
    movsd -64(%rbp), %xmm5          # pL
    movsd -88(%rbp), %xmm6          # pR
    subsd %xmm6, %xmm5              # pL - pR
    addsd %xmm5, %xmm2              # numerator
    
    movsd -72(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    movsd -80(%rbp), %xmm3
    subsd %xmm3, %xmm1              # SR - uR
    mulsd %xmm1, %xmm0              # rR * (SR - uR)
    
    movsd -48(%rbp), %xmm1
    movsd -112(%rbp), %xmm3
    movsd -56(%rbp), %xmm4
    subsd %xmm4, %xmm3              # SL - uL
    mulsd %xmm3, %xmm1              # rL * (SL - uL)
    
    subsd %xmm1, %xmm0              # denominator
    divsd %xmm0, %xmm2              # qs
    movsd %xmm2, -288(%rbp)
    
    # Compute nL, dL, nR, dR, ps
    movsd -112(%rbp), %xmm0         # SL
    movsd -56(%rbp), %xmm1          # uL
    subsd %xmm1, %xmm0              # SL - uL
    movsd %xmm0, -296(%rbp)         # nL
    
    movsd -112(%rbp), %xmm0         # SL
    movsd -288(%rbp), %xmm1         # qs
    subsd %xmm1, %xmm0              # SL - qs
    movsd %xmm0, -304(%rbp)         # dL
    
    movsd -120(%rbp), %xmm0         # SR
    movsd -80(%rbp), %xmm1          # uR
    subsd %xmm1, %xmm0              # SR - uR
    movsd %xmm0, -312(%rbp)         # nR
    
    movsd -120(%rbp), %xmm0         # SR
    movsd -288(%rbp), %xmm1         # qs
    subsd %xmm1, %xmm0              # SR - qs
    movsd %xmm0, -320(%rbp)         # dR
    
    # ps = rL * nL * (qs - uL) + pL
    movsd -48(%rbp), %xmm0          # rL
    movsd -296(%rbp), %xmm1         # nL
    mulsd %xmm1, %xmm0
    movsd -288(%rbp), %xmm1         # qs
    movsd -56(%rbp), %xmm2          # uL
    subsd %xmm2, %xmm1              # qs - uL
    mulsd %xmm1, %xmm0
    movsd -64(%rbp), %xmm1          # pL
    addsd %xmm1, %xmm0              # ps
    movsd %xmm0, -328(%rbp)
    
    # Check qs >= 0
    movsd -288(%rbp), %xmm0         # qs
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae .Lriemann_hllc_qs_pos
    
    # qs < 0 and SR >= 0?
    movsd -120(%rbp), %xmm0         # SR
    ucomisd %xmm1, %xmm0
    jb .Lriemann_hllc_SR_neg
    
    # HLLC right star region
    # Compute UR*
    movsd -168(%rbp), %xmm0         # UR[0]
    movsd -312(%rbp), %xmm1         # nR
    divsd -320(%rbp), %xmm1
    mulsd %xmm1, %xmm0              # UR[0] * nR / dR
    movsd %xmm0, -336(%rbp)         # US[0]
    
    movsd -336(%rbp), %xmm0
    movsd -288(%rbp), %xmm1         # qs
    mulsd %xmm1, %xmm0
    movsd %xmm0, -344(%rbp)         # US[1]
    
    movsd -184(%rbp), %xmm0         # UR[2]
    movsd -312(%rbp), %xmm1         # nR
    divsd -320(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -352(%rbp)         # US[2]
    
    movsd -192(%rbp), %xmm0         # UR[3]
    movsd -312(%rbp), %xmm1         # nR
    divsd -320(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -360(%rbp)         # US[3]
    
    movsd -200(%rbp), %xmm0         # UR[4]
    movsd -312(%rbp), %xmm1         # nR
    divsd -320(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -328(%rbp), %xmm1         # ps
    movsd -288(%rbp), %xmm2         # qs
    mulsd %xmm2, %xmm1
    movsd -88(%rbp), %xmm2          # pR
    movsd -80(%rbp), %xmm3          # uR
    mulsd %xmm3, %xmm2              # pR * uR
    subsd %xmm2, %xmm1              # ps*qs - pR*uR
    divsd -320(%rbp), %xmm1
    addsd %xmm1, %xmm0              # US[4]
    movsd %xmm0, -368(%rbp)
    
    movsd $-120.0, %xmm0            # S = SR
    mov -40(%rbp), %rax             # F
    
    xor %ecx, %ecx
.Lriemann_hllc_SR_update_loop:
    cmp $5, %ecx
    jge .Lriemann_hllc_end
    
    movsd -248(%rcx, 8), %xmm1      # FR[v]
    movsd -120(%rbp), %xmm2         # SR
    movsd -336(%rcx, 8), %xmm3      # US[v]
    movsd -176(%rcx, 8), %xmm4      # UR[v]
    subsd %xmm4, %xmm3              # US[v] - UR[v]
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1              # F = FR + SR * (US - UR)
    
    movsd %xmm1, 0(%rax, %rcx, 8)
    
    inc %ecx
    jmp .Lriemann_hllc_SR_update_loop
    
.Lriemann_hllc_SR_neg:
    # SR < 0, use FR
    mov -40(%rbp), %rax
    xor %ecx, %ecx
.Lriemann_hllc_SR_neg_loop:
    cmp $5, %ecx
    jge .Lriemann_hllc_end
    movsd -248(%rcx, 8), %xmm0
    movsd %xmm0, 0(%rax, %rcx, 8)
    inc %ecx
    jmp .Lriemann_hllc_SR_neg_loop
    
.Lriemann_hllc_qs_pos:
    # qs >= 0 and SL >= 0?
    movsd -112(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jb .Lriemann_hllc_SL_neg
    
    # HLLC left star region
    # Compute UL*
    movsd -128(%rbp), %xmm0         # UL[0]
    movsd -296(%rbp), %xmm1         # nL
    divsd -304(%rbp), %xmm1
    mulsd %xmm1, %xmm0              # UL[0] * nL / dL
    movsd %xmm0, -336(%rbp)         # US[0]
    
    movsd -336(%rbp), %xmm0
    movsd -288(%rbp), %xmm1         # qs
    mulsd %xmm1, %xmm0
    movsd %xmm0, -344(%rbp)         # US[1]
    
    movsd -144(%rbp), %xmm0         # UL[2]
    movsd -296(%rbp), %xmm1         # nL
    divsd -304(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -352(%rbp)         # US[2]
    
    movsd -152(%rbp), %xmm0         # UL[3]
    movsd -296(%rbp), %xmm1         # nL
    divsd -304(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -360(%rbp)         # US[3]
    
    movsd -160(%rbp), %xmm0         # UL[4]
    movsd -296(%rbp), %xmm1         # nL
    divsd -304(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -328(%rbp), %xmm1         # ps
    movsd -288(%rbp), %xmm2         # qs
    mulsd %xmm2, %xmm1
    movsd -64(%rbp), %xmm2          # pL
    movsd -56(%rbp), %xmm3          # uL
    mulsd %xmm3, %xmm2              # pL * uL
    subsd %xmm2, %xmm1              # ps*qs - pL*uL
    divsd -304(%rbp), %xmm1
    addsd %xmm1, %xmm0              # US[4]
    movsd %xmm0, -368(%rbp)
    
    mov -40(%rbp), %rax             # F
    
    xor %ecx, %ecx
.Lriemann_hllc_SL_update_loop:
    cmp $5, %ecx
    jge .Lriemann_hllc_end
    
    movsd -208(%rcx, 8), %xmm1      # FL[v]
    movsd -112(%rbp), %xmm2         # SL
    movsd -336(%rcx, 8), %xmm3      # US[v]
    movsd -128(%rcx, 8), %xmm4      # UL[v]
    subsd %xmm4, %xmm3              # US[v] - UL[v]
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1              # F = FL + SL * (US - UL)
    
    movsd %xmm1, 0(%rax, %rcx, 8)
    
    inc %ecx
    jmp .Lriemann_hllc_SL_update_loop
    
.Lriemann_hllc_SL_neg:
    # SL < 0, use FL
    mov -40(%rbp), %rax
    xor %ecx, %ecx
.Lriemann_hllc_SL_neg_loop:
    cmp $5, %ecx
    jge .Lriemann_hllc_end
    movsd -208(%rcx, 8), %xmm0
    movsd %xmm0, 0(%rax, %rcx, 8)
    inc %ecx
    jmp .Lriemann_hllc_SL_neg_loop
    
.Lriemann_hllc_SL_pos:
    # SL >= 0, use FL
    mov -40(%rbp), %rax
    xor %ecx, %ecx
.Lriemann_hllc_SL_pos_loop:
    cmp $5, %ecx
    jge .Lriemann_hllc_end
    movsd -208(%rcx, 8), %xmm0
    movsd %xmm0, 0(%rax, %rcx, 8)
    inc %ecx
    jmp .Lriemann_hllc_SL_pos_loop
    
.Lriemann_hllc_end:
.Lriemann_end:
    add $384, %rsp
    pop %rbp
    ret
