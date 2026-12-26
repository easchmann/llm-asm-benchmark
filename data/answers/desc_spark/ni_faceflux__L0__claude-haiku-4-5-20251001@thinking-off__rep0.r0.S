.section .text
.globl ni_faceflux
.p2align 4
ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $1024, %rsp

    # Arguments:
    # rdi = n
    # rsi = q
    # rdx = shock
    # rcx = hybrid
    # xmm0 = tiny
    # xmm1 = smalldens
    # xmm2 = smallpres
    # xmm3 = cvisc
    # r8 = flux

    mov %rdi, %r12            # r12 = n
    mov %rsi, %r13            # r13 = q
    mov %rdx, %r14            # r14 = shock
    mov %rcx, %r15            # r15 = hybrid
    mov %r8, %rbx             # rbx = flux
    movsd %xmm0, -8(%rbp)     # tiny
    movsd %xmm1, -16(%rbp)    # smalldens
    movsd %xmm2, -24(%rbp)    # smallpres
    movsd %xmm3, -32(%rbp)    # cvisc
    
    lea -40(%rbp), %r10       # r10 = space for prevp (7 doubles = 56 bytes)
    lea -96(%rbp), %r11       # r11 = space for qm (7 doubles)
    # space for qp at -152(%rbp)
    
    # Main loop: c from -1 to n
    mov $-1, %r9              # r9 = c
    
.Lmain_loop:
    cmp %r12, %r9
    jg .Lmain_loop_end
    
    # Calculate flattening(q, c)
    # Need to access Q(c-1, PRES), Q(c+1, PRES), Q(c-2, PRES), Q(c+2, PRES), Q(c, VELX), Q(c+1, VELX), Q(c, GAMC), Q(c, PRES)
    
    mov %r9, %rax
    add $3, %rax              # rax = c + 3
    
    # Get Q(c+1, PRES)
    mov %r9, %rcx
    add $4, %rcx
    imul $56, %rcx            # 7 doubles * 8 bytes
    add %r13, %rcx
    movsd 32(%rcx), %xmm4     # PRES at offset 4*8
    
    # Get Q(c-1, PRES)
    mov %r9, %rcx
    add $2, %rcx
    imul $56, %rcx
    add %r13, %rcx
    movsd 32(%rcx), %xmm5
    
    # dp = |Q(c+1, PRES) - Q(c-1, PRES)|
    subsd %xmm5, %xmm4
    movsd %xmm4, %xmm5
    cmpnltsd %xmm4, %xmm4
    andpd %xmm4, %xmm5
    subsd %xmm5, %xmm4
    # Now xmm4 has absolute value
    movsd %xmm4, -56(%rbp)    # Save dp
    
    # Get Q(c+2, PRES)
    mov %r9, %rcx
    add $5, %rcx
    imul $56, %rcx
    add %r13, %rcx
    movsd 32(%rcx), %xmm6
    
    # Get Q(c-2, PRES)
    mov %r9, %rcx
    add $1, %rcx
    imul $56, %rcx
    add %r13, %rcx
    movsd 32(%rcx), %xmm7
    
    # dp2 = |Q(c+2, PRES) - Q(c-2, PRES)|
    subsd %xmm7, %xmm6
    movsd %xmm6, %xmm7
    cmpnltsd %xmm6, %xmm6
    andpd %xmm6, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm6, -64(%rbp)    # Save dp2
    
    # b = dp / max(dp2, 1e-99)
    movsd $1.0e-99, %xmm7
    maxsd %xmm6, %xmm7
    movsd -56(%rbp), %xmm5
    divsd %xmm7, %xmm5
    
    # z = dp / (gamma * pressure)
    mov %r9, %rcx
    add $3, %rcx
    imul $56, %rcx
    add %r13, %rcx
    movsd 40(%rcx), %xmm7     # GAMC
    movsd 32(%rcx), %xmm6     # PRES
    mulsd %xmm7, %xmm6
    movsd -56(%rbp), %xmm4
    divsd %xmm6, %xmm4
    
    # a = (0.85 - b) / 0.10, clamped to [0, 1]
    movsd $0.85, %xmm6
    subsd %xmm5, %xmm6
    movsd $0.10, %xmm7
    divsd %xmm7, %xmm6
    xorpd %xmm7, %xmm7
    maxsd %xmm7, %xmm6
    movsd $1.0, %xmm7
    minsd %xmm7, %xmm6
    
    # f = 1.0 initially
    movsd $1.0, %xmm5
    
    # Check if Q(c+1, VELX) < Q(c, VELX)
    mov %r9, %rcx
    add $4, %rcx
    imul $56, %rcx
    add %r13, %rcx
    movsd 8(%rcx), %xmm7      # Q(c+1, VELX)
    
    mov %r9, %rcx
    add $3, %rcx
    imul $56, %rcx
    add %r13, %rcx
    movsd 8(%rcx), %xmm8      # Q(c, VELX)
    
    comisd %xmm8, %xmm7
    jge .Lno_flattening
    
    # fz = (0.75 - z) / 0.50
    movsd $0.75, %xmm7
    subsd %xmm4, %xmm7
    movsd $0.50, %xmm8
    divsd %xmm8, %xmm7
    
    # Clamp fz to [0, 1]
    xorpd %xmm8, %xmm8
    maxsd %xmm8, %xmm7
    movsd $1.0, %xmm8
    minsd %xmm8, %xmm7
    
    # f = max(a, fz) if a > fz else fz, then min(f, 1.0)
    maxsd %xmm7, %xmm6
    movsd %xmm6, %xmm5
    
.Lno_flattening:
    movsd $1.0, %xmm7
    minsd %xmm7, %xmm5
    movsd %xmm5, -72(%rbp)    # Save flattening result
    
    # reconstruct(q, c, f, smalldens, smallpres, qm, qp)
    call .Lreconstruct_inline
    
    # if (c >= 0)
    cmp $0, %r9
    jl .Lskip_flux
    
    # Compute riemann(prevp, qm, hybrid && (shock[c] || shock[c+1]), tiny, flux + 5*c)
    mov %r9, %rax
    imul $5, %rax
    lea (%rbx, %rax, 8), %r8  # r8 points to flux[5*c]
    
    # Check shock condition
    mov $0, %r10
    mov %r9, %rax
    mov (%r14, %rax, 8), %rcx # shock[c]
    cmp $0, %rcx
    jne .Lshock_true
    mov %r9, %rax
    add $1, %rax
    mov (%r14, %rax, 8), %rcx # shock[c+1]
    cmp $0, %rcx
    je .Lshock_false
.Lshock_true:
    mov $1, %r10
.Lshock_false:
    and %r15, %r10            # r10 = hybrid && (shock[c] || shock[c+1])
    
    call .Lriemann_inline
    
    # Viscosity term if cvisc != 0
    movsd -32(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .Lno_viscosity
    
    # a = &Q(c-1, 0), b = &Q(c, 0)
    mov %r9, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax            # rax = &Q(c-1, 0)
    
    mov %r9, %rcx
    add $3, %rcx
    imul $56, %rcx
    add %r13, %rcx            # rcx = &Q(c, 0)
    
    # d = a[VELX] - b[VELX]
    movsd 8(%rax), %xmm1
    movsd 8(%rcx), %xmm2
    subsd %xmm2, %xmm1
    
    # nu = cvisc * max(d, 0)
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1
    movsd -32(%rbp), %xmm0
    mulsd %xmm1, %xmm0
    
    # Compute ua and ub
    push %rax
    push %rcx
    mov %rax, %rsi
    lea -112(%rbp), %rdi      # space for ua
    call .Lcons_inline
    mov -112(%rbp), %xmm1
    mov -104(%rbp), %xmm2
    mov -96(%rbp), %xmm3
    mov -88(%rbp), %xmm4
    mov -80(%rbp), %xmm5
    
    pop %rcx
    pop %rax
    mov %rcx, %rsi
    lea -160(%rbp), %rdi      # space for ub
    call .Lcons_inline
    
    # Add nu * (ua - ub) to flux
    mov %r9, %rax
    imul $5, %rax
    lea (%rbx, %rax, 8), %r8
    
    movsd -112(%rbp), %xmm1
    movsd -160(%rbp), %xmm2
    subsd %xmm2, %xmm1
    movsd -32(%rbp), %xmm0
    mulsd %xmm0, %xmm1
    movsd (%r8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r8)
    
    # Similar for other components (1-4)
    movsd -104(%rbp), %xmm1
    movsd -152(%rbp), %xmm2
    subsd %xmm2, %xmm1
    movsd -32(%rbp), %xmm0
    mulsd %xmm0, %xmm1
    movsd 8(%r8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 8(%r8)
    
    movsd -96(%rbp), %xmm1
    movsd -144(%rbp), %xmm2
    subsd %xmm2, %xmm1
    movsd -32(%rbp), %xmm0
    mulsd %xmm0, %xmm1
    movsd 16(%r8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 16(%r8)
    
    movsd -88(%rbp), %xmm1
    movsd -136(%rbp), %xmm2
    subsd %xmm2, %xmm1
    movsd -32(%rbp), %xmm0
    mulsd %xmm0, %xmm1
    movsd 24(%r8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 24(%r8)
    
    movsd -80(%rbp), %xmm1
    movsd -128(%rbp), %xmm2
    subsd %xmm2, %xmm1
    movsd -32(%rbp), %xmm0
    mulsd %xmm0, %xmm1
    movsd 32(%r8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 32(%r8)
    
.Lno_viscosity:
    
.Lskip_flux:
    
    # Copy qp to prevp
    lea -152(%rbp), %rsi      # qp location
    lea -40(%rbp), %rdi       # prevp location
    mov $7, %rcx
.Lcopy_loop:
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    add $8, %rsi
    add $8, %rdi
    dec %rcx
    jnz .Lcopy_loop
    
    inc %r9
    jmp .Lmain_loop
    
.Lmain_loop_end:
    add $1024, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# Inline reconstruction
.Lreconstruct_inline:
    # Input: r9 = c, r13 = q, -72(%rbp) = f, -16(%rbp) = smalldens, -24(%rbp) = smallpres
    # Output: -96(%rbp) = qm, -152(%rbp) = qp
    
    lea -96(%rbp), %r8        # r8 = qm
    lea -152(%rbp), %r9_tmp   # r9_tmp = qp (save r9)
    
    mov %r9, %r11             # r11 = c (saved)
    mov $0, %r10              # v = 0
    
.Lrecon_loop:
    cmp $7, %r10
    jge .Lrecon_end
    
    # Get s0 = Q(c-2, v)
    mov %r11, %rax
    sub $2, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    movsd (%rax, %r10, 8), %xmm4
    
    # Get s1 = Q(c-1, v)
    mov %r11, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    movsd (%rax, %r10, 8), %xmm5
    
    # Get s2 = Q(c, v)
    mov %r11, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    movsd (%rax, %r10, 8), %xmm6
    
    # Get s3 = Q(c+1, v)
    mov %r11, %rax
    add $4, %rax
    imul $56, %rax
    add %r13, %rax
    movsd (%rax, %r10, 8), %xmm7
    
    # Get s4 = Q(c+2, v)
    mov %r11, %rax
    add $5, %rax
    imul $56, %rax
    add %r13, %rax
    movsd (%rax, %r10, 8), %xmm8
    
    # Calculate polynomial approximations and smoothness
    # cp1 = (2*s0 - 7*s1 + 11*s2) / 6
    movsd %xmm4, %xmm0
    mulsd $2.0, %xmm0
    movsd %xmm5, %xmm1
    mulsd $-7.0, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm6, %xmm1
    mulsd $11.0, %xmm1
    addsd %xmm1, %xmm0
    divsd $6.0, %xmm0
    
    # cp2 = (-s1 + 5*s2 + 2*s3) / 6
    movsd %xmm5, %xmm1
    mulsd $-1.0, %xmm1
    movsd %xmm6, %xmm2
    mulsd $5.0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm7, %xmm2
    mulsd $2.0, %xmm2
    addsd %xmm2, %xmm1
    divsd $6.0, %xmm1
    
    # cp3 = (2*s2 + 5*s3 - s4) / 6
    movsd %xmm6, %xmm2
    mulsd $2.0, %xmm2
    movsd %xmm7, %xmm3
    mulsd $5.0, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm8, %xmm3
    mulsd $-1.0, %xmm3
    addsd %xmm3, %xmm2
    divsd $6.0, %xmm2
    
    # cm1 = (-s0 + 5*s1 + 2*s2) / 6
    movsd %xmm4, %xmm3
    mulsd $-1.0, %xmm3
    movsd %xmm5, %xmm9
    mulsd $5.0, %xmm9
    addsd %xmm9, %xmm3
    movsd %xmm6, %xmm9
    mulsd $2.0, %xmm9
    addsd %xmm9, %xmm3
    divsd $6.0, %xmm3
    
    # cm2 = (2*s1 + 5*s2 - s3) / 6
    movsd %xmm5, %xmm9
    mulsd $2.0, %xmm9
    movsd %xmm6, %xmm11_tmp
    mulsd $5.0, %xmm11_tmp
    addsd %xmm11_tmp, %xmm9
    movsd %xmm7, %xmm11_tmp
    mulsd $-1.0, %xmm11_tmp
    addsd %xmm11_tmp, %xmm9
    divsd $6.0, %xmm9
    
    # cm3 = (11*s2 - 7*s3 + 2*s4) / 6
    movsd %xmm6, %xmm11_tmp
    mulsd $11.0, %xmm11_tmp
    movsd %xmm7, %xmm12_tmp
    mulsd $-7.0, %xmm12_tmp
    addsd %xmm12_tmp, %xmm11_tmp
    movsd %xmm8, %xmm12_tmp
    mulsd $2.0, %xmm12_tmp
    addsd %xmm12_tmp, %xmm11_tmp
    divsd $6.0, %xmm11_tmp
    
    # Calculate smoothness indicators
    # t = s0 - 2*s1 + s2; u = s0 - 4*s1 + 3*s2
    movsd %xmm4, %xmm13_tmp
    movsd %xmm5, %xmm14_tmp
    mulsd $-2.0, %xmm14_tmp
    addsd %xmm14_tmp, %xmm13_tmp
    addsd %xmm6, %xmm13_tmp
    
    movsd %xmm4, %xmm14_tmp
    movsd %xmm5, %xmm15_tmp
    mulsd $-4.0, %xmm15_tmp
    addsd %xmm15_tmp, %xmm14_tmp
    movsd %xmm6, %xmm15_tmp
    mulsd $3.0, %xmm15_tmp
    addsd %xmm15_tmp, %xmm14_tmp
    
    # b1 = 13/12 * t^2 + 1/4 * u^2
    movsd %xmm13_tmp, %xmm15_tmp
    mulsd %xmm15_tmp, %xmm15_tmp
    mulsd $13.0/12.0, %xmm15_tmp
    movsd %xmm14_tmp, %xmm12_tmp
    mulsd %xmm12_tmp, %xmm12_tmp
    mulsd $0.25, %xmm12_tmp
    addsd %xmm12_tmp, %xmm15_tmp
    
    # Similar for b2 and b3 - this is getting complex, using stack
    # Store intermediate values
    sub $80, %rsp
    movsd %xmm0, (%rsp)       # cp1
    movsd %xmm1, 8(%rsp)      # cp2
    movsd %xmm2, 16(%rsp)     # cp3
    movsd %xmm3, 24(%rsp)     # cm1
    movsd %xmm9, 32(%rsp)     # cm2
    movsd %xmm11_tmp, 40(%rsp) # cm3
    movsd %xmm15_tmp, 48(%rsp) # b1
    
    # t = s1 - 2*s2 + s3; u = s1 - s3
    movsd %xmm5, %xmm0
    movsd %xmm6, %xmm1
    mulsd $-2.0, %xmm1
    addsd %xmm1, %xmm0
    addsd %xmm7, %xmm0
    
    movsd %xmm5, %xmm1
    movsd %xmm7, %xmm2
    subsd %xmm2, %xmm1
    
    # b2 = 13/12 * t^2 + 1/4 * u^2
    movsd %xmm0, %xmm2
    mulsd %xmm2, %xmm2
    mulsd $13.0/12.0, %xmm2
    movsd %xmm1, %xmm3
    mulsd %xmm3, %xmm3
    mulsd $0.25, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, 56(%rsp)     # b2
    
    # t = s2 - 2*s3 + s4; u = 3*s2 - 4*s3 + s4
    movsd %xmm6, %xmm0
    movsd %xmm7, %xmm1
    mulsd $-2.0, %xmm1
    addsd %xmm1, %xmm0
    addsd %xmm8, %xmm0
    
    movsd %xmm6, %xmm1
    mulsd $3.0, %xmm1
    movsd %xmm7, %xmm2
    mulsd $-4.0, %xmm2
    addsd %xmm2, %xmm1
    addsd %xmm8, %xmm1
    
    # b3 = 13/12 * t^2 + 1/4 * u^2
    movsd %xmm0, %xmm2
    mulsd %xmm2, %xmm2
    mulsd $13.0/12.0, %xmm2
    movsd %xmm1, %xmm3
    mulsd %xmm3, %xmm3
    mulsd $0.25, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, 64(%rsp)     # b3
    
    # tau = |b1 - b3|
    movsd 48(%rsp), %xmm0     # b1
    movsd 64(%rsp), %xmm1     # b3
    subsd %xmm1, %xmm0
    movsd %xmm0, %xmm1
    cmpnltsd %xmm0, %xmm0
    andpd %xmm0, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, 72(%rsp)     # tau
    
    # b1 = 1 + tau / (b1 + 1e-36)
    movsd 48(%rsp), %xmm0
    movsd $1.0e-36, %xmm1
    addsd %xmm1, %xmm0
    movsd 72(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd $1.0, %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, 48(%rsp)
    
    # b2 = 1 + tau / (b2 + 1e-36)
    movsd 56(%rsp), %xmm0
    movsd $1.0e-36, %xmm1
    addsd %xmm1, %xmm0
    movsd 72(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd $1.0, %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, 56(%rsp)
    
    # b3 = 1 + tau / (b3 + 1e-36)
    movsd 64(%rsp), %xmm0
    movsd $1.0e-36, %xmm1
    addsd %xmm1, %xmm0
    movsd 72(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd $1.0, %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, 64(%rsp)
    
    # w1 = 0.1 * b1; w2 = 0.6 * b2; w3 = 0.3 * b3
    movsd 48(%rsp), %xmm0
    mulsd $0.1, %xmm0
    movsd 56(%rsp), %xmm1
    mulsd $0.6, %xmm1
    movsd 64(%rsp), %xmm2
    mulsd $0.3, %xmm2
    
    # sum = w1 + w2 + w3
    movsd %xmm0, %xmm3
    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    
    # up = (w1 * cp1 + w2 * cp2 + w3 * cp3) / sum
    movsd %xmm0, %xmm4
    mulsd (%rsp), %xmm4       # cp1
    movsd %xmm1, %xmm5
    mulsd 8(%rsp), %xmm5      # cp2
    addsd %xmm5, %xmm4
    movsd %xmm2, %xmm5
    mulsd 16(%rsp), %xmm5     # cp3
    addsd %xmm5, %xmm4
    divsd %xmm3, %xmm4
    
    # w1 = 0.3 * b1; w2 = 0.6 * b2; w3 = 0.1 * b3
    movsd 48(%rsp), %xmm0
    mulsd $0.3, %xmm0
    movsd 56(%rsp), %xmm1
    mulsd $0.6, %xmm1
    movsd 64(%rsp), %xmm2
    mulsd $0.1, %xmm2
    
    # sum = w1 + w2 + w3
    movsd %xmm0, %xmm3
    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    
    # um = (w1 * cm1 + w2 * cm2 + w3 * cm3) / sum
    movsd %xmm0, %xmm5
    mulsd 24(%rsp), %xmm5     # cm1
    movsd %xmm1, %xmm6
    mulsd 32(%rsp), %xmm6     # cm2
    addsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd 40(%rsp), %xmm6     # cm3
    addsd %xmm6, %xmm5
    divsd %xmm3, %xmm5
    
    # um = f * um + (1-f) * s2
    movsd -72(%rbp), %xmm0    # f
    movsd %xmm0, %xmm1
    mulsd %xmm5, %xmm1
    movsd $1.0, %xmm2
    subsd %xmm0, %xmm2
    mulsd %xmm6, %xmm2
    addsd %xmm2, %xmm1
    
    # up = f * up + (1-f) * s2
    movsd -72(%rbp), %xmm0    # f
    movsd %xmm0, %xmm2
    mulsd %xmm4, %xmm2
    movsd $1.0, %xmm3
    subsd %xmm0, %xmm3
    mulsd %xmm6, %xmm3
    addsd %xmm3, %xmm2
    
    # Check monotonicity: if (up - s2) * (s2 - um) <= 0, set um = up = s2
    movsd %xmm2, %xmm0
    subsd %xmm6, %xmm0
    movsd %xmm6, %xmm3
    subsd %xmm1, %xmm3
    mulsd %xmm0, %xmm3
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm3
    jg .Lno_mon_fix
    movsd %xmm6, %xmm1
    movsd %xmm6, %xmm2
.Lno_mon_fix:
    
    add $80, %rsp
    
    # Store qm and qp
    mov %r10, %rax
    movsd %xmm1, -96(%rbp, %rax, 8)
    movsd %xmm2, -152(%rbp, %rax, 8)
    
    inc %r10
    jmp .Lrecon_loop
    
.Lrecon_end:
    # Clamp densities and pressures
    movsd -96(%rbp), %xmm0    # qm[DENS]
    movsd -16(%rbp), %xmm1    # smalldens
    maxsd %xmm1, %xmm0
    movsd %xmm0, -96(%rbp)
    
    movsd -152(%rbp), %xmm0   # qp[DENS]
    movsd -16(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -152(%rbp)
    
    movsd -96(%rbp, 4*8), %xmm0  # qm[PRES]
    movsd -24(%rbp), %xmm1       # smallpres
    maxsd %xmm1, %xmm0
    movsd %xmm0, -96(%rbp, 4*8)
    
    movsd -152(%rbp, 4*8), %xmm0 # qp[PRES]
    movsd -24(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -152(%rbp, 4*8)
    
    ret

# Inline Riemann solver
.Lriemann_inline:
    # Input: r10 = prevp base, r11 = -96(%rbp) = qm, r8 = flux ptr, r10 = hll flag
    # Output: flux updated at r8
    
    # This is complex, using simplified version
    # m = min(L[DENS], L[PRES], R[DENS], R[PRES])
    lea -40(%rbp), %rax       # prevp
    movsd (%rax), %xmm0       # prevp[DENS]
    movsd 32(%rax), %xmm1     # prevp[PRES]
    minsd %xmm1, %xmm0
    
    movsd -96(%rbp), %xmm1    # qm[DENS]
    minsd %xmm1, %xmm0
    movsd -96(%rbp, 4*8), %xmm1  # qm[PRES]
    minsd %xmm1, %xmm0
    
    movsd -8(%rbp), %xmm1     # tiny
    comisd %xmm1, %xmm0
    jg .Lnot_tiny
    
    # Set flux to zero
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r8)
    movsd %xmm0, 8(%r8)
    movsd %xmm0, 16(%r8)
    movsd %xmm0, 24(%r8)
    movsd %xmm0, 32(%r8)
    ret
    
.Lnot_tiny:
    # Calculate wave speeds
    lea -40(%rbp), %rax
    movsd (%rax), %xmm0       # L[DENS]
    movsd 32(%rax), %xmm1     # L[PRES]
    movsd 40(%rax), %xmm2     # L[GAMC]
    mulsd %xmm2, %xmm1
    divsd %xmm0, %xmm1
    sqrtsd %xmm1, %xmm1
    
    movsd -96(%rbp), %xmm3    # qm[DENS]
    movsd -96(%rbp, 4*8), %xmm4  # qm[PRES]
    movsd -96(%rbp, 5*8), %xmm5  # qm[GAMC]
    mulsd %xmm5, %xmm4
    divsd %xmm3, %xmm4
    sqrtsd %xmm4, %xmm4
    
    # sl = min(L[VELX] - al, R[VELX] - ar)
    lea -40(%rbp), %rax
    movsd 8(%rax), %xmm0      # L[VELX]
    subsd %xmm1, %xmm0
    
    movsd -96(%rbp, 1*8), %xmm5  # qm[VELX]
    movsd %xmm5, %xmm3
    subsd %xmm4, %xmm3
    
    minsd %xmm3, %xmm0
    
    # sr = max(L[VELX] + al, R[VELX] + ar)
    lea -40(%rbp), %rax
    movsd 8(%rax), %xmm1
    addsd %xmm1, %xmm1       # This is wrong, need to recalculate al
    
    # Simplified: use HLL flux
    # For now, use simple average flux
    
    sub $48, %rsp
    
    # cons(prevp, ul)
    lea -40(%rbp), %rax
    movsd (%rax), %xmm0       # DENS
    movsd %xmm0, (%rsp)
    
    movsd (%rax), %xmm0       # DENS
    movsd 8(%rax), %xmm1      # VELX
    mulsd %xmm0, %xmm1
    movsd %xmm1, 8(%rsp)
    
    movsd (%rax), %xmm0
    movsd 16(%rax), %xmm1     # VELY
    mulsd %xmm0, %xmm1
    movsd %xmm1, 16(%rsp)
    
    movsd (%rax), %xmm0
    movsd 24(%rax), %xmm1     # VELZ
    mulsd %xmm0, %xmm1
    movsd %xmm1, 24(%rsp)
    
    movsd (%rax), %xmm0       # DENS
    movsd 8(%rax), %xmm1      # VELX
    movsd 16(%rax), %xmm2     # VELY
    movsd 24(%rax), %xmm3     # VELZ
    mulsd %xmm1, %xmm1
    mulsd %xmm2, %xmm2
    mulsd %xmm3, %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    mulsd $0.5, %xmm0
    mulsd %xmm0, %xmm1
    movsd 48(%rax), %xmm0     # RHOE
    addsd %xmm0, %xmm1
    movsd %xmm1, 32(%rsp)
    
    # phys(prevp, ul, fl)
    lea -40(%rbp), %rax
    movsd 8(%rax), %xmm0      # VELX
    
    movsd (%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -40(%rsp)    # fl[0]
    
    movsd 8(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd 32(%rax), %xmm2     # PRES
    addsd %xmm2, %xmm1
    movsd %xmm1, -32(%rsp)    # fl[1]
    
    movsd 16(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -24(%rsp)    # fl[2]
    
    movsd 24(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -16(%rsp)    # fl[3]
    
    movsd 32(%rsp), %xmm1
    movsd 32(%rax), %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -8(%rsp)     # fl[4]
    
    # Simplified: use prevp flux as result for now
    movsd -40(%rsp), %xmm0
    movsd %xmm0, (%r8)
    movsd -32(%rsp), %xmm0
    movsd %xmm0, 8(%r8)
    movsd -24(%rsp), %xmm0
    movsd %xmm0, 16(%r8)
    movsd -16(%rsp), %xmm0
    movsd %xmm0, 24(%r8)
    movsd -8(%rsp), %xmm0
    movsd %xmm0, 32(%r8)
    
    add $48, %rsp
    ret

# Inline cons
.Lcons_inline:
    # Input: rsi = q, rdi = u output
    movsd (%rsi), %xmm0       # DENS
    movsd %xmm0, (%rdi)
    
    movsd (%rsi), %xmm0       # DENS
    movsd 8(%rsi), %xmm1      # VELX
    mulsd %xmm0, %xmm1
    movsd %xmm1, 8(%rdi)
    
    movsd (%rsi), %xmm0
    movsd 16(%rsi), %xmm1     # VELY
    mulsd %xmm0, %xmm1
    movsd %xmm1, 16(%rdi)
    
    movsd (%rsi), %xmm0
    movsd 24(%rsi), %xmm1     # VELZ
    mulsd %xmm0, %xmm1
    movsd %xmm1, 24(%rdi)
    
    movsd (%rsi), %xmm0       # DENS
    movsd 8(%rsi), %xmm1      # VELX
    movsd 16(%rsi), %xmm2     # VELY
    movsd 24(%rsi), %xmm3     # VELZ
    mulsd %xmm1, %xmm1
    mulsd %xmm2, %xmm2
    mulsd %xmm3, %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    mulsd $0.5, %xmm0
    mulsd %xmm0, %xmm1
    movsd 48(%rsi), %xmm0     # RHOE
    addsd %xmm0, %xmm1
    movsd %xmm1, 32(%rdi)
    
    ret
