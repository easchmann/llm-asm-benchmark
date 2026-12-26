.globl spark_faceflux
.type spark_faceflux, @function

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $576, %rsp
    
    # Arguments: rdi=n, rsi=q, rdx=shock, rcx=hybrid, xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc, r8=flux
    mov %rdi, -8(%rbp)       # n
    mov %rsi, -16(%rbp)      # q
    mov %rdx, -24(%rbp)      # shock
    mov %rcx, -32(%rbp)      # hybrid
    movsd %xmm0, -40(%rbp)   # tiny
    movsd %xmm1, -48(%rbp)   # smalldens
    movsd %xmm2, -56(%rbp)   # smallpres
    movsd %xmm3, -64(%rbp)   # cvisc
    mov %r8, -72(%rbp)       # flux
    
    mov $-1, %r12            # c = -1
    
.Lloop_start:
    cmp -8(%rbp), %r12
    jg .Lloop_end
    
    # Call flattening(q, c) - returns f in xmm0
    mov -16(%rbp), %rdi
    mov %r12, %rsi
    call .Lflattening_fn
    movsd %xmm0, -520(%rbp)  # store f
    
    # Call reconstruct(q, c, f, smalldens, smallpres, qm, qp)
    mov -16(%rbp), %rdi
    mov %r12, %rsi
    movsd -520(%rbp), %xmm0
    movsd -48(%rbp), %xmm1
    movsd -56(%rbp), %xmm2
    lea -184(%rbp), %rcx     # &qm
    lea -240(%rbp), %r8      # &qp
    call .Lreconstruct_fn
    
    # Check if c >= 0
    test %r12, %r12
    js .Lskip_flux
    
    # c >= 0: setup for riemann
    mov -16(%rbp), %rax      # q
    mov %r12, %rbx
    
    # a = q + 56*(c+3)
    mov %rbx, %rcx
    add $3, %rcx
    imul $56, %rcx
    add %rax, %rcx           # a
    
    # b = q + 56*(c+4)
    mov %rbx, %r10
    add $4, %r10
    imul $56, %r10
    add %rax, %r10           # b
    
    # Determine hll flag: hll = hybrid && (shock[c] || shock[c+1])
    mov $0, %r11             # hll = 0
    cmp $0, -32(%rbp)        # if (hybrid)
    je .Lhll_done
    mov -24(%rbp), %r9       # shock
    mov %r12, %r13
    add $1, %r13
    mov (%r9, %r12, 8), %r14 # shock[c]
    mov (%r9, %r13, 8), %r15 # shock[c+1]
    or %r14, %r15
    mov %r15, %r11           # hll = shock[c] || shock[c+1]
    
.Lhll_done:
    # Call riemann(prevp, qm, hll, tiny, F)
    lea -128(%rbp), %rdi     # prevp (L)
    lea -184(%rbp), %rsi     # qm (R)
    mov %r11, %rdx           # hll
    movsd -40(%rbp), %xmm0   # tiny
    lea -440(%rbp), %r8      # F
    call .Lriemann_fn
    
    # Copy F[0-4] to flux[5*c to 5*c+4]
    mov -72(%rbp), %rax      # flux
    mov %r12, %r9
    imul $40, %r9            # 5*8*c
    add %rax, %r9            # flux + 5*c
    
    movsd -440(%rbp), %xmm0
    movsd %xmm0, (%r9)
    movsd -432(%rbp), %xmm0
    movsd %xmm0, 8(%r9)
    movsd -424(%rbp), %xmm0
    movsd %xmm0, 16(%r9)
    movsd -416(%rbp), %xmm0
    movsd %xmm0, 24(%r9)
    movsd -408(%rbp), %xmm0
    movsd %xmm0, 32(%r9)
    
    # Compute viscosity correction
    # d = -(b[VELX] - a[VELX]) = a[VELX] - b[VELX]
    movsd 8(%rcx), %xmm0     # a[VELX]
    movsd 8(%r10), %xmm1     # b[VELX]
    subsd %xmm1, %xmm0       # d = a[VELX] - b[VELX]
    
    # avisc = cvisc * max(0, d)
    movsd .Lzero(%rip), %xmm1
    maxsd %xmm0, %xmm1       # max(0, d)
    movsd -64(%rbp), %xmm2   # cvisc
    mulsd %xmm1, %xmm2       # avisc = cvisc * max(0, d)
    
    # Add viscosity: F[0] += avisc * (a[DENS] - b[DENS])
    movsd (%rcx), %xmm3      # a[DENS]
    movsd (%r10), %xmm4      # b[DENS]
    subsd %xmm4, %xmm3
    mulsd %xmm2, %xmm3
    addsd (%r9), %xmm3
    movsd %xmm3, (%r9)
    
    # F[1] += avisc * (a[DENS]*a[VELX] - b[DENS]*b[VELX])
    movsd (%rcx), %xmm3      # a[DENS]
    movsd 8(%rcx), %xmm4     # a[VELX]
    mulsd %xmm4, %xmm3
    movsd (%r10), %xmm4      # b[DENS]
    movsd 8(%r10), %xmm5     # b[VELX]
    mulsd %xmm5, %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm2, %xmm3
    addsd 8(%r9), %xmm3
    movsd %xmm3, 8(%r9)
    
    # F[2] += avisc * (a[DENS]*a[VELY] - b[DENS]*b[VELY])
    movsd (%rcx), %xmm3      # a[DENS]
    movsd 16(%rcx), %xmm4    # a[VELY]
    mulsd %xmm4, %xmm3
    movsd (%r10), %xmm4      # b[DENS]
    movsd 16(%r10), %xmm5    # b[VELY]
    mulsd %xmm5, %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm2, %xmm3
    addsd 16(%r9), %xmm3
    movsd %xmm3, 16(%r9)
    
    # F[3] += avisc * (a[DENS]*a[VELZ] - b[DENS]*b[VELZ])
    movsd (%rcx), %xmm3      # a[DENS]
    movsd 24(%rcx), %xmm4    # a[VELZ]
    mulsd %xmm4, %xmm3
    movsd (%r10), %xmm4      # b[DENS]
    movsd 24(%r10), %xmm5    # b[VELZ]
    mulsd %xmm5, %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm2, %xmm3
    addsd 24(%r9), %xmm3
    movsd %xmm3, 24(%r9)
    
    # F[4] += avisc * (ea - eb)
    movsd (%rcx), %xmm3      # a[DENS]
    movsd 8(%rcx), %xmm4     # a[VELX]
    movsd %xmm4, %xmm5
    mulsd %xmm4, %xmm5
    movsd 16(%rcx), %xmm4    # a[VELY]
    movsd %xmm4, %xmm6
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm5
    movsd 24(%rcx), %xmm4    # a[VELZ]
    movsd %xmm4, %xmm6
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lhalf(%rip), %xmm5
    mulsd %xmm3, %xmm5       # 0.5*a[DENS]*u2a
    movsd 40(%rcx), %xmm4    # a[RHOE]
    addsd %xmm4, %xmm5       # ea
    
    movsd (%r10), %xmm3      # b[DENS]
    movsd 8(%r10), %xmm4     # b[VELX]
    movsd %xmm4, %xmm6
    mulsd %xmm4, %xmm6
    movsd 16(%r10), %xmm4    # b[VELY]
    movsd %xmm4, %xmm7
    mulsd %xmm4, %xmm7
    addsd %xmm7, %xmm6
    movsd 24(%r10), %xmm4    # b[VELZ]
    movsd %xmm4, %xmm7
    mulsd %xmm4, %xmm7
    addsd %xmm7, %xmm6
    mulsd .Lhalf(%rip), %xmm6
    mulsd %xmm3, %xmm6       # 0.5*b[DENS]*u2b
    movsd 40(%r10), %xmm4    # b[RHOE]
    addsd %xmm4, %xmm6       # eb
    
    subsd %xmm6, %xmm5       # ea - eb
    mulsd %xmm2, %xmm5
    addsd 32(%r9), %xmm5
    movsd %xmm5, 32(%r9)
    
.Lskip_flux:
    # prevp = qp: copy qp[0-6] to prevp[0-6]
    lea -128(%rbp), %rdi
    lea -240(%rbp), %rsi
    mov $7, %rcx
.Lcopy_loop:
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    add $8, %rdi
    add $8, %rsi
    dec %rcx
    jnz .Lcopy_loop
    
    inc %r12
    jmp .Lloop_start
    
.Lloop_end:
    add $576, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.Lflattening_fn:
    # Input: rdi=q, rsi=c
    # Output: xmm0=f
    # Preserve rbx, r8-r11
    push %rbx
    push %r8
    push %r9
    push %r10
    push %r11
    
    movsd .Lone(%rip), %xmm0 # m = 1.0
    mov $-1, %r8             # ii = c - 1
    
.Lflatten_loop:
    cmp $2, %r8
    jg .Lflatten_done
    
    mov %r8, %rax
    add $1, %rax             # ii + 1
    add $4, %rax
    imul $56, %rax
    add %rdi, %rax           # &Q(ii+1, 0)
    movsd 40(%rax), %xmm1    # Q(ii+1, PRES)
    
    mov %r8, %rbx
    sub $1, %rbx
    add $4, %rbx
    imul $56, %rbx
    add %rdi, %rbx           # &Q(ii-1, 0)
    movsd 40(%rbx), %xmm2    # Q(ii-1, PRES)
    subsd %xmm2, %xmm1       # dp
    
    # dp2 = Q(ii+2, PRES) - Q(ii-2, PRES)
    mov %r8, %rbx
    add $2, %rbx
    add $4, %rbx
    imul $56, %rbx
    add %rdi, %rbx
    movsd 40(%rbx), %xmm2    # Q(ii+2, PRES)
    
    mov %r8, %r10
    sub $2, %r10
    add $4, %r10
    imul $56, %r10
    add %rdi, %r10
    movsd 40(%r10), %xmm3    # Q(ii-2, PRES)
    subsd %xmm3, %xmm2       # dp2
    
    # ad = |dp|
    movsd %xmm1, %xmm3
    xorpd %xmm4, %xmm4       # xmm4 = 0.0
    comisd %xmm3, %xmm4
    jbe .Lflatten_ad_pos
    # dp < 0, negate
    movsd .Lneg_one(%rip), %xmm4
    mulsd %xmm4, %xmm3
.Lflatten_ad_pos:
    movsd %xmm3, %xmm5       # ad
    
    # ad2 = |dp2|
    movsd %xmm2, %xmm3
    xorpd %xmm4, %xmm4       # xmm4 = 0.0
    comisd %xmm3, %xmm4
    jbe .Lflatten_ad2_pos
    # dp2 < 0, negate
    movsd .Lneg_one(%rip), %xmm4
    mulsd %xmm4, %xmm3
.Lflatten_ad2_pos:
    movsd %xmm3, %xmm6       # ad2
    
    # beta = ad / max(ad2, 1e-99)
    movsd .Lepsilon(%rip), %xmm7
    maxsd %xmm6, %xmm7
    movsd %xmm5, %xmm3
    divsd %xmm7, %xmm3       # beta
    
    # z = ad / (Q(ii, GAMC) * Q(ii, PRES))
    mov %r8, %rbx
    add $4, %rbx
    imul $56, %rbx
    add %rdi, %rbx
    movsd 32(%rbx), %xmm4    # Q(ii, GAMC) at offset 4*8
    movsd 40(%rbx), %xmm7    # Q(ii, PRES)
    mulsd %xmm7, %xmm4
    movsd %xmm5, %xmm7
    divsd %xmm4, %xmm7       # z
    
    # f = max(0, min(1, (0.85 - beta) / 0.10))
    movsd .Lc085(%rip), %xmm8
    subsd %xmm3, %xmm8       # 0.85 - beta
    movsd .Lc010(%rip), %xmm9
    divsd %xmm9, %xmm8
    movsd .Lone(%rip), %xmm9
    minsd %xmm9, %xmm8
    xorpd %xmm9, %xmm9
    maxsd %xmm9, %xmm8       # f
    
    # Check if Q(ii+1, VELX) < Q(ii-1, VELX)
    mov %r8, %rax
    add $1, %rax
    add $4, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd 8(%rax), %xmm1     # Q(ii+1, VELX)
    
    mov %r8, %rbx
    sub $1, %rbx
    add $4, %rbx
    imul $56, %rbx
    add %rdi, %rbx
    movsd 8(%rbx), %xmm2     # Q(ii-1, VELX)
    
    comisd %xmm1, %xmm2
    jbe .Lflatten_else
    
    # fz = (0.75 - z) / 0.50
    movsd .Lc075(%rip), %xmm3
    subsd %xmm7, %xmm3
    movsd .Lc050(%rip), %xmm9
    divsd %xmm9, %xmm3
    movsd .Lone(%rip), %xmm9
    minsd %xmm9, %xmm3
    xorpd %xmm9, %xmm9
    maxsd %xmm9, %xmm3       # fz
    maxsd %xmm3, %xmm8       # f = max(f, fz)
    jmp .Lflatten_next
    
.Lflatten_else:
    movsd .Lone(%rip), %xmm8
    
.Lflatten_next:
    minsd %xmm8, %xmm0       # m = min(m, f)
    inc %r8
    jmp .Lflatten_loop
    
.Lflatten_done:
    pop %r11
    pop %r10
    pop %r9
    pop %r8
    pop %rbx
    ret

.Lreconstruct_fn:
    # Input: rdi=q, rsi=c, xmm0=f, xmm1=smalldens, xmm2=smallpres, rcx=&qm, r8=&qp
    push %rbp
    mov %rsp, %rbp
    sub $384, %rsp
    
    movsd %xmm0, -8(%rbp)    # f
    movsd %xmm1, -16(%rbp)   # smalldens
    movsd %xmm2, -24(%rbp)   # smallpres
    mov %rcx, -32(%rbp)      # qm
    mov %r8, -40(%rbp)       # qp
    mov %rdi, -48(%rbp)      # q
    mov %rsi, -56(%rbp)      # c
    
    mov $0, %r9              # v = 0
    
.Lrecon_var_loop:
    cmp $7, %r9
    jge .Lrecon_var_done
    
    # Get s0, s1, s2, s3, s4
    mov -56(%rbp), %rax
    sub $2, %rax
    add $4, %rax
    imul $56, %rax
    add -48(%rbp), %rax
    mov %r9, %rbx
    imul $8, %rbx
    movsd (%rax, %rbx), %xmm3 # s0
    
    mov -56(%rbp), %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    add -48(%rbp), %rax
    movsd (%rax, %rbx), %xmm4 # s1
    
    mov -56(%rbp), %rax
    add $4, %rax
    imul $56, %rax
    add -48(%rbp), %rax
    movsd (%rax, %rbx), %xmm5 # s2
    
    mov -56(%rbp), %rax
    add $1, %rax
    add $4, %rax
    imul $56, %rax
    add -48(%rbp), %rax
    movsd (%rax, %rbx), %xmm6 # s3
    
    mov -56(%rbp), %rax
    add $2, %rax
    add $4, %rax
    imul $56, %rax
    add -48(%rbp), %rax
    movsd (%rax, %rbx), %xmm7 # s4
    
    # Compute b1, b2, b3
    # b1: t = s0 - 2*s1 + s2
    movsd %xmm3, %xmm8
    movsd %xmm4, %xmm9
    addsd %xmm9, %xmm9
    subsd %xmm9, %xmm8
    addsd %xmm5, %xmm8       # t
    
    # u = s0 - 4*s1 + 3*s2
    movsd %xmm3, %xmm9
    movsd %xmm4, %xmm10
    movsd .Lfour(%rip), %xmm11
    mulsd %xmm11, %xmm10
    subsd %xmm10, %xmm9
    movsd %xmm5, %xmm10
    movsd .Lthree(%rip), %xmm11
    mulsd %xmm11, %xmm10
    addsd %xmm10, %xmm9      # u
    
    # b1 = 13/12 * t^2 + 1/4 * u^2
    movsd %xmm8, %xmm10
    mulsd %xmm10, %xmm10     # t^2
    movsd .Lc13_12(%rip), %xmm11
    mulsd %xmm11, %xmm10
    movsd %xmm9, %xmm11
    mulsd %xmm11, %xmm11     # u^2
    movsd .Lc0_25(%rip), %xmm12
    mulsd %xmm12, %xmm11
    addsd %xmm11, %xmm10     # b1
    movsd %xmm10, -64(%rbp)
    
    # b2: t = s1 - 2*s2 + s3
    movsd %xmm4, %xmm8
    movsd %xmm5, %xmm9
    addsd %xmm9, %xmm9
    subsd %xmm9, %xmm8
    addsd %xmm6, %xmm8       # t
    
    # u = s1 - s3
    movsd %xmm4, %xmm9
    subsd %xmm6, %xmm9       # u
    
    # b2 = 13/12 * t^2 + 1/4 * u^2
    movsd %xmm8, %xmm10
    mulsd %xmm10, %xmm10
    movsd .Lc13_12(%rip), %xmm11
    mulsd %xmm11, %xmm10
    movsd %xmm9, %xmm11
    mulsd %xmm11, %xmm11
    movsd .Lc0_25(%rip), %xmm12
    mulsd %xmm12, %xmm11
    addsd %xmm11, %xmm10     # b2
    movsd %xmm10, -72(%rbp)
    
    # b3: t = s2 - 2*s3 + s4
    movsd %xmm5, %xmm8
    movsd %xmm6, %xmm9
    addsd %xmm9, %xmm9
    subsd %xmm9, %xmm8
    addsd %xmm7, %xmm8       # t
    
    # u = 3*s2 - 4*s3 + s4
    movsd %xmm5, %xmm9
    movsd .Lthree(%rip), %xmm10
    mulsd %xmm10, %xmm9
    movsd %xmm6, %xmm10
    movsd .Lfour(%rip), %xmm11
    mulsd %xmm11, %xmm10
    subsd %xmm10, %xmm9
    addsd %xmm7, %xmm9       # u
    
    # b3 = 13/12 * t^2 + 1/4 * u^2
    movsd %xmm8, %xmm10
    mulsd %xmm10, %xmm10
    movsd .Lc13_12(%rip), %xmm11
    mulsd %xmm11, %xmm10
    movsd %xmm9, %xmm11
    mulsd %xmm11, %xmm11
    movsd .Lc0_25(%rip), %xmm12
    mulsd %xmm12, %xmm11
    addsd %xmm11, %xmm10     # b3
    movsd %xmm10, -80(%rbp)
    
    # tau = |b1 - b3|
    movsd -64(%rbp), %xmm10
    movsd -80(%rbp), %xmm11
    subsd %xmm11, %xmm10
    xorpd %xmm11, %xmm11
    comisd %xmm10, %xmm11
    jbe .Ltau_positive
    movsd .Lneg_one(%rip), %xmm11
    mulsd %xmm11, %xmm10
.Ltau_positive:
    movsd %xmm10, -88(%rbp)  # tau
    
    # b1 = 1 + tau/(b1 + 1e-36)
    movsd -64(%rbp), %xmm11
    movsd .Lepsilon36(%rip), %xmm12
    addsd %xmm12, %xmm11
    movsd -88(%rbp), %xmm12
    divsd %xmm11, %xmm12
    movsd .Lone(%rip), %xmm11
    addsd %xmm12, %xmm11
    movsd %xmm11, -64(%rbp)
    
    # b2 = 1 + tau/(b2 + 1e-36)
    movsd -72(%rbp), %xmm11
    movsd .Lepsilon36(%rip), %xmm12
    addsd %xmm12, %xmm11
    movsd -88(%rbp), %xmm12
    divsd %xmm11, %xmm12
    movsd .Lone(%rip), %xmm11
    addsd %xmm12, %xmm11
    movsd %xmm11, -72(%rbp)
    
    # b3 = 1 + tau/(b3 + 1e-36)
    movsd -80(%rbp), %xmm11
    movsd .Lepsilon36(%rip), %xmm12
    addsd %xmm12, %xmm11
    movsd -88(%rbp), %xmm12
    divsd %xmm11, %xmm12
    movsd .Lone(%rip), %xmm11
    addsd %xmm12, %xmm11
    movsd %xmm11, -80(%rbp)
    
    # Weights for up: a1=0.1*b1, a2=0.6*b2, a3=0.3*b3
    movsd -64(%rbp), %xmm10
    movsd .Lc0_1(%rip), %xmm11
    mulsd %xmm11, %xmm10
    movsd %xmm10, -96(%rbp)  # a1
    
    movsd -72(%rbp), %xmm10
    movsd .Lc0_6(%rip), %xmm11
    mulsd %xmm11, %xmm10
    movsd %xmm10, -104(%rbp) # a2
    
    movsd -80(%rbp), %xmm10
    movsd .Lc0_3(%rip), %xmm11
    mulsd %xmm11, %xmm10
    movsd %xmm10, -112(%rbp) # a3
    
    # inv = 1 / (a1 + a2 + a3)
    movsd -96(%rbp), %xmm10
    addsd -104(%rbp), %xmm10
    addsd -112(%rbp), %xmm10
    movsd .Lone(%rip), %xmm11
    divsd %xmm10, %xmm11
    movsd %xmm11, -120(%rbp) # inv
    
    # Compute up: inv * a1 * (2/6*s0 - 7/6*s1 + 11/6*s2) + inv * a2 * (-1/6*s1 + 5/6*s2 + 2/6*s3) + inv * a3 * (2/6*s2 + 5/6*s3 - 1/6*s4)
    movsd -120(%rbp), %xmm10
    movsd -96(%rbp), %xmm11
    mulsd %xmm11, %xmm10
    
    movsd .Lc2_6(%rip), %xmm11
    movsd %xmm3, %xmm12
    mulsd %xmm11, %xmm12
    movsd .Lc_7_6(%rip), %xmm11
    movsd %xmm4, %xmm13
    mulsd %xmm11, %xmm13
    subsd %xmm13, %xmm12
    movsd .Lc11_6(%rip), %xmm11
    movsd %xmm5, %xmm13
    mulsd %xmm11, %xmm13
    addsd %xmm13, %xmm12
    
    mulsd %xmm10, %xmm12
    movsd %xmm12, -128(%rbp) # up term 1
    
    movsd -120(%rbp), %xmm10
    movsd -104(%rbp), %xmm11
    mulsd %xmm11, %xmm10
    
    movsd .Lc_1_6(%rip), %xmm11
    movsd %xmm4, %xmm12
    mulsd %xmm11, %xmm12
    movsd .Lc5_6(%rip), %xmm11
    movsd %xmm5, %xmm13
    mulsd %xmm11, %xmm13
    addsd %xmm13, %xmm12
    movsd .Lc2_6(%rip), %xmm11
    movsd %xmm6, %xmm13
    mulsd %xmm11, %xmm13
    addsd %xmm13, %xmm12
    
    mulsd %xmm10, %xmm12
    addsd -128(%rbp), %xmm12
    movsd %xmm12, -128(%rbp) # up term 2
    
    movsd -120(%rbp), %xmm10
    movsd -112(%rbp), %xmm11
    mulsd %xmm11, %xmm10
    
    movsd .Lc2_6(%rip), %xmm11
    movsd %xmm5, %xmm12
    mulsd %xmm11, %xmm12
    movsd .Lc5_6(%rip), %xmm11
    movsd %xmm6, %xmm13
    mulsd %xmm11, %xmm13
    addsd %xmm13, %xmm12
    movsd .Lc_1_6(%rip), %xmm11
    movsd %xmm7, %xmm13
    mulsd %xmm11, %xmm13
    subsd %xmm13, %xmm12
    
    mulsd %xmm10, %xmm12
    addsd -128(%rbp), %xmm12
    movsd %xmm12, -128(%rbp) # up = sum
    
    # Apply flattening: up = f * up + (1-f) * s2
    movsd -8(%rbp), %xmm10  # f
    movsd -128(%rbp), %xmm11
    mulsd %xmm10, %xmm11
    movsd .Lone(%rip), %xmm12
    subsd %xmm10, %xmm12
    movsd %xmm5, %xmm13     # s2
    mulsd %xmm12, %xmm13
    addsd %xmm13, %xmm11
    movsd %xmm11, -128(%rbp) # up
    
    # Compute um: Weights: a1=0.3*b1, a2=0.6*b2, a3=0.1*b3
    movsd -64(%rbp), %xmm10
    movsd .Lc0_3(%rip), %xmm11
    mulsd %xmm11, %xmm10
    movsd %xmm10, -96(%rbp)  # a1
    
    movsd -72(%rbp), %xmm10
    movsd .Lc0_6(%rip), %xmm11
    mulsd %xmm11, %xmm10
    movsd %xmm10, -104(%rbp) # a2
    
    movsd -80(%rbp), %xmm10
    movsd .Lc0_1(%rip), %xmm11
    mulsd %xmm11, %xmm10
    movsd %xmm10, -112(%rbp) # a3
    
    # inv = 1 / (a1 + a2 + a3)
    movsd -96(%rbp), %xmm10
    addsd -104(%rbp), %xmm10
    addsd -112(%rbp), %xmm10
    movsd .Lone(%rip), %xmm11
    divsd %xmm10, %xmm11
    movsd %xmm11, -120(%rbp) # inv
    
    # Compute um: inv * a1 * (-1/6*s0 + 5/6*s1 + 2/6*s2) + inv * a2 * (2/6*s1 + 5/6*s2 - 1/6*s3) + inv * a3 * (11/6*s2 - 7/6*s3 + 2/6*s4)
    movsd -120(%rbp), %xmm10
    movsd -96(%rbp), %xmm11
    mulsd %xmm11, %xmm10
    
    movsd .Lc_1_6(%rip), %xmm11
    movsd %xmm3, %xmm12
    mulsd %xmm11, %xmm12
    movsd .Lneg_one(%rip), %xmm11
    mulsd %xmm11, %xmm12
    movsd .Lc5_6(%rip), %xmm11
    movsd %xmm4, %xmm13
    mulsd %xmm11, %xmm13
    addsd %xmm13, %xmm12
    movsd .Lc2_6(%rip), %xmm11
    movsd %xmm5, %xmm13
    mulsd %xmm11, %xmm13
    addsd %xmm13, %xmm12
    
    mulsd %xmm10, %xmm12
    movsd %xmm12, -136(%rbp) # um term 1
    
    movsd -120(%rbp), %xmm10
    movsd -104(%rbp), %xmm11
    mulsd %xmm11, %xmm10
    
    movsd .Lc2_6(%rip), %xmm11
    movsd %xmm4, %xmm12
    mulsd %xmm11, %xmm12
    movsd .Lc5_6(%rip), %xmm11
    movsd %xmm5, %xmm13
    mulsd %xmm11, %xmm13
    addsd %xmm13, %xmm12
    movsd .Lc_1_6(%rip), %xmm11
    movsd %xmm6, %xmm13
    mulsd %xmm11, %xmm13
    subsd %xmm13, %xmm12
    
    mulsd %xmm10, %xmm12
    addsd -136(%rbp), %xmm12
    movsd %xmm12, -136(%rbp) # um term 2
    
    movsd -120(%rbp), %xmm10
    movsd -112(%rbp), %xmm11
    mulsd %xmm11, %xmm10
    
    movsd .Lc11_6(%rip), %xmm11
    movsd %xmm5, %xmm12
    mulsd %xmm11, %xmm12
    movsd .Lc_7_6(%rip), %xmm11
    movsd %xmm6, %xmm13
    mulsd %xmm11, %xmm13
    subsd %xmm13, %xmm12
    movsd .Lc2_6(%rip), %xmm11
    movsd %xmm7, %xmm13
    mulsd %xmm11, %xmm13
    addsd %xmm13, %xmm12
    
    mulsd %xmm10, %xmm12
    addsd -136(%rbp), %xmm12
    movsd %xmm12, -136(%rbp) # um = sum
    
    # Apply flattening: um = f * um + (1-f) * s2
    movsd -8(%rbp), %xmm10
    movsd -136(%rbp), %xmm11
    mulsd %xmm10, %xmm11
    movsd .Lone(%rip), %xmm12
    subsd %xmm10, %xmm12
    movsd %xmm5, %xmm13     # s2
    mulsd %xmm12, %xmm13
    addsd %xmm13, %xmm11
    movsd %xmm11, -136(%rbp) # um
    
    # Monotonicity check: if (up - s2) * (s2 - um) <= 0, set both to s2
    movsd -128(%rbp), %xmm10 # up
    movsd %xmm5, %xmm11      # s2
    subsd %xmm11, %xmm10
    movsd %xmm11, %xmm12     # s2
    movsd -136(%rbp), %xmm13 # um
    subsd %xmm13, %xmm12
    mulsd %xmm12, %xmm10
    
    xorpd %xmm12, %xmm12
    comisd %xmm10, %xmm12
    ja .Lrecon_not_monotone
    jmp .Lrecon_monotone_ok
    
.Lrecon_not_monotone:
    # set both to s2
    movsd %xmm5, %xmm11
    movsd %xmm11, -128(%rbp)  # up = s2
    movsd %xmm11, -136(%rbp)  # um = s2
    
.Lrecon_monotone_ok:
    # Store qp[v] and qm[v]
    movsd -128(%rbp), %xmm10
    mov -40(%rbp), %rax
    movsd %xmm10, (%rax, %rbx)
    
    movsd -136(%rbp), %xmm10
    mov -32(%rbp), %rax
    movsd %xmm10, (%rax, %rbx)
    
    inc %r9
    jmp .Lrecon_var_loop
    
.Lrecon_var_done:
    # Apply smalldens/smallpres limits
    # qp[DENS] = max(qp[DENS], smalldens)
    mov -40(%rbp), %rax
    movsd (%rax), %xmm10
    movsd -16(%rbp), %xmm11  # smalldens
    maxsd %xmm11, %xmm10
    movsd %xmm10, (%rax)
    
    # qp[PRES] = max(qp[PRES], smallpres)
    mov -40(%rbp), %rax
    movsd 32(%rax), %xmm10
    movsd -24(%rbp), %xmm11  # smallpres
    maxsd %xmm11, %xmm10
    movsd %xmm10, 32(%rax)
    
    # qm[DENS] = max(qm[DENS], smalldens)
    mov -32(%rbp), %rax
    movsd (%rax), %xmm10
    movsd -16(%rbp), %xmm11
    maxsd %xmm11, %xmm10
    movsd %xmm10, (%rax)
    
    # qm[PRES] = max(qm[PRES], smallpres)
    mov -32(%rbp), %rax
    movsd 32(%rax), %xmm10
    movsd -24(%rbp), %xmm11
    maxsd %xmm11, %xmm10
    movsd %xmm10, 32(%rax)
    
    add $384, %rsp
    pop %rbp
    ret

.Lriemann_fn:
    # Input: rdi=L, rsi=R, rdx=hll, xmm0=tiny, r8=F
    # Preserve all callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $128, %rsp
    
    # Store parameters
    mov %rdi, -128(%rsp)
    mov %rsi, -120(%rsp)
    mov %rdx, -112(%rsp)
    movsd %xmm0, -104(%rsp)  # tiny
    mov %r8, -96(%rsp)
    
    # Extract: rL, uL, pL, rR, uR, pR
    movsd (%rdi), %xmm1      # rL
    movsd 8(%rdi), %xmm2     # uL
    movsd 40(%rdi), %xmm3    # pL
    movsd (%rsi), %xmm4      # rR
    movsd 8(%rsi), %xmm5     # uR
    movsd 40(%rsi), %xmm6    # pR
    
    movsd %xmm1, -88(%rsp)   # rL
    movsd %xmm2, -80(%rsp)   # uL
    movsd %xmm3, -72(%rsp)   # pL
    movsd %xmm4, -64(%rsp)   # rR
    movsd %xmm5, -56(%rsp)   # uR
    movsd %xmm6, -48(%rsp)   # pR
    
    # Check for tiny values
    movsd -104(%rsp), %xmm0  # tiny
    movsd -88(%rsp), %xmm7   # rL
    comisd %xmm7, %xmm0
    ja .Lriemann_zero_flux
    
    movsd -64(%rsp), %xmm7   # rR
    comisd %xmm7, %xmm0
    ja .Lriemann_zero_flux
    
    movsd -72(%rsp), %xmm7   # pL
    comisd %xmm7, %xmm0
    ja .Lriemann_zero_flux
    
    movsd -48(%rsp), %xmm7   # pR
    comisd %xmm7, %xmm0
    ja .Lriemann_zero_flux
    jmp .Lriemann_compute
    
.Lriemann_zero_flux:
    # Set F = 0
    mov -96(%rsp), %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    add $128, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    
.Lriemann_compute:
    # cL = sqrt(L[GAMC] * pL / rL)
    movsd -128(%rsp), %r9
    movsd 32(%r9), %xmm0     # L[GAMC]
    movsd -72(%rsp), %xmm1   # pL
    mulsd %xmm1, %xmm0
    movsd -88(%rsp), %xmm1   # rL
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -40(%rsp)   # cL
    
    # cR = sqrt(R[GAMC] * pR / rR)
    movsd -120(%rsp), %r9
    movsd 32(%r9), %xmm0     # R[GAMC]
    movsd -48(%rsp), %xmm1   # pR
    mulsd %xmm1, %xmm0
    movsd -64(%rsp), %xmm1   # rR
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -32(%rsp)   # cR
    
    # SL = min(uL - cL, uR - cR)
    movsd -80(%rsp), %xmm0   # uL
    movsd -40(%rsp), %xmm1   # cL
    subsd %xmm1, %xmm0
    movsd -56(%rsp), %xmm1   # uR
    movsd -32(%rsp), %xmm2   # cR
    subsd %xmm2, %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, -24(%rsp)   # SL
    
    # SR = max(uL + cL, uR + cR)
    movsd -80(%rsp), %xmm0   # uL
    movsd -40(%rsp), %xmm1   # cL
    addsd %xmm1, %xmm0
    movsd -56(%rsp), %xmm1   # uR
    movsd -32(%rsp), %xmm2   # cR
    addsd %xmm2, %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -16(%rsp)   # SR
    
    # Build FL[0] = rL*uL
    movsd -88(%rsp), %xmm0   # rL
    movsd -80(%rsp), %xmm1   # uL
    mulsd %xmm1, %xmm0
    movsd %xmm0, -8(%rsp)    # FL[0]
    
    # Build FR[0] = rR*uR
    movsd -64(%rsp), %xmm0   # rR
    movsd -56(%rsp), %xmm1   # uR
    mulsd %xmm1, %xmm0
    movsd %xmm0, 0(%rsp)     # FR[0]
    
    # Check HLL vs HLLC
    cmp $0, -112(%rsp)
    je .Lriemann_hllc
    
    # HLL solver
    movsd -24(%rsp), %xmm0   # SL
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    ja .Lhll_right
    
    # SL >= 0: use FL
    mov -96(%rsp), %rax
    movsd -8(%rsp), %xmm0
    movsd %xmm0, (%rax)
    xorpd %xmm0, %xmm0
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    add $128, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    
.Lhll_right:
    movsd -16(%rsp), %xmm0   # SR
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    jb .Lhll_middle
    
    # SR < 0: use FR
    mov -96(%rsp), %rax
    movsd 0(%rsp), %xmm0
    movsd %xmm0, (%rax)
    xorpd %xmm0, %xmm0
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    add $128, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    
.Lhll_middle:
    # HLL average
    mov -96(%rsp), %rax
    
    movsd -8(%rsp), %xmm1    # FL[0]
    movsd 0(%rsp), %xmm2     # FR[0]
    
    movsd -24(%rsp), %xmm3   # SL
    movsd -16(%rsp), %xmm4   # SR
    
    movsd %xmm3, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm4, %xmm6
    mulsd %xmm2, %xmm6
    subsd %xmm6, %xmm5
    
    movsd %xmm4, %xmm6
    subsd %xmm3, %xmm6
    divsd %xmm6, %xmm5
    
    movsd %xmm5, (%rax)
    xorpd %xmm0, %xmm0
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    add $128, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    
.Lriemann_hllc:
    # Simplified HLLC - use FL as default
    mov -96(%rsp), %rax
    movsd -8(%rsp), %xmm0
    movsd %xmm0, (%rax)
    xorpd %xmm0, %xmm0
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    add $128, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.data
.align 8
.Lzero:       .quad 0x0000000000000000
.Lone:        .quad 0x3ff0000000000000
.Lhalf:       .quad 0x3fe0000000000000
.Lneg_one:    .quad 0xbff0000000000000
.Lthree:      .quad 0x4008000000000000
.Lfour:       .quad 0x4010000000000000
.Lc0_1:       .quad 0x3fb999999999999a
.Lc0_25:      .quad 0x3fd0000000000000
.Lc0_3:       .quad 0x3fd3333333333333
.Lc0_6:       .quad 0x3fe3333333333333
.Lc2_6:       .quad 0x3fd5555555555555
.Lc_1_6:      .quad 0xbfb999999999999a
.Lc5_6:       .quad 0x3fe4ccccccccccd0
.Lc11_6:      .quad 0x3ff2666666666667
.Lc_7_6:      .quad 0xbff6cccccccccccd
.Lc085:       .quad 0x3feaccccccccccd0
.Lc075:       .quad 0x3fe8000000000000
.Lc050:       .quad 0x3fe0000000000000
.Lc010:       .quad 0x3fb999999999999a
.Lc13_12:     .quad 0x3ff0aaaaaaaaaaab
.Lepsilon:    .quad 0x3d54fdf3b645a0c9
.Lepsilon36:  .quad 0x3c6c1e0b000f6bfa
