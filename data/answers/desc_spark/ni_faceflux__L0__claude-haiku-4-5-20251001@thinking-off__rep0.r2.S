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
    sub $256, %rsp

    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = q
    # rdx = shock
    # rcx = hybrid
    # xmm0 = tiny
    # xmm1 = smalldens
    # xmm2 = smallpres
    # xmm3 = cvisc
    # r8 = flux

    mov %rdi, %r12                # r12 = n
    mov %rsi, %r13                # r13 = q
    mov %rdx, %r14                # r14 = shock
    mov %rcx, %r15                # r15 = hybrid
    mov %r8, %rbx                 # rbx = flux
    
    movsd %xmm0, -8(%rbp)         # [rbp-8] = tiny
    movsd %xmm1, -16(%rbp)        # [rbp-16] = smalldens
    movsd %xmm2, -24(%rbp)        # [rbp-24] = smallpres
    movsd %xmm3, -32(%rbp)        # [rbp-32] = cvisc
    
    # prevp at -96(%rbp), qm at -160(%rbp), qp at -224(%rbp)
    mov $-1, %r9                  # r9 = c, loop counter
    
.Lmain_loop:
    cmp %r12, %r9
    jg .Lmain_loop_end
    
    # Compute flattening factor
    mov %r9, %rax
    call .Lcompute_flattening
    movsd %xmm0, -240(%rbp)       # store f
    
    # Reconstruct for cell c
    call .Ldo_reconstruct
    
    # if (c >= 0) compute flux
    cmp $0, %r9
    jl .Lskip_flux_calc
    
    # Compute riemann(prevp, qm, hll_flag, tiny, flux + 5*c)
    mov %r9, %rax
    imul $40, %rax                # 5 * 8 bytes per flux element
    add %rbx, %rax                # rax = &flux[5*c]
    
    # Determine HLL flag: hybrid && (shock[c] || shock[c+1])
    mov $0, %r10
    cmp $0, %r15
    je .Lskip_hll_check
    mov %r9, %rcx
    mov (%r14, %rcx, 8), %r10     # shock[c]
    mov %r9, %rcx
    add $1, %rcx
    mov (%r14, %rcx, 8), %rcx     # shock[c+1]
    or %rcx, %r10                 # r10 = shock[c] || shock[c+1]
    
.Lskip_hll_check:
    # rax = flux pointer, r10 = hll flag, prevp/qm on stack
    call .Ldo_riemann
    
    # Add viscosity if cvisc != 0
    movsd -32(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .Lno_viscosity
    
    call .Ldo_viscosity
    
.Lno_viscosity:
.Lskip_flux_calc:
    
    # Copy qp to prevp for next iteration
    lea -224(%rbp), %rsi          # qp location
    lea -96(%rbp), %rdi           # prevp location
    mov $7, %rcx
.Lcopy_qp_loop:
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    add $8, %rsi
    add $8, %rdi
    dec %rcx
    jnz .Lcopy_qp_loop
    
    inc %r9
    jmp .Lmain_loop
    
.Lmain_loop_end:
    add $256, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# Helper: compute Q(i, v) index
# Input: rax = i, rcx = v
# Output: rax = q + 7*(i+3)*8 + v*8
.Lq_index:
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    add %rcx, %rax
    ret

# Compute flattening factor for cell c (r9)
# Output: xmm0 = f
.Lcompute_flattening:
    push %rbx
    sub $80, %rsp
    
    # dp = |Q(c+1, PRES) - Q(c-1, PRES)|
    mov %r9, %rax
    add $1, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 32(%rax), %xmm0         # Q(c+1, PRES)
    
    mov %r9, %rbx
    sub $1, %rbx
    imul $56, %rbx
    add %r13, %rbx
    movsd 32(%rbx), %xmm1         # Q(c-1, PRES)
    
    subsd %xmm1, %xmm0
    # Absolute value
    movapd %xmm0, %xmm1
    psrlq $63, %xmm1
    psllq $63, %xmm1
    pxor %xmm1, %xmm0
    psubq %xmm1, %xmm0
    movsd %xmm0, (%rsp)            # dp
    
    # dp2 = |Q(c+2, PRES) - Q(c-2, PRES)|
    mov %r9, %rax
    add $2, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 32(%rax), %xmm0
    
    mov %r9, %rbx
    sub $2, %rbx
    imul $56, %rbx
    add %r13, %rbx
    movsd 32(%rbx), %xmm1
    
    subsd %xmm1, %xmm0
    movapd %xmm0, %xmm1
    psrlq $63, %xmm1
    psllq $63, %xmm1
    pxor %xmm1, %xmm0
    psubq %xmm1, %xmm0
    movsd %xmm0, 8(%rsp)           # dp2
    
    # b = dp / max(dp2, 1e-99)
    movsd 8(%rsp), %xmm0
    movsd .LC_tiny_val(%rip), %xmm1
    maxsd %xmm1, %xmm0
    movsd (%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 16(%rsp)          # b
    
    # z = dp / (gamma * pressure)
    mov %r9, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 40(%rax), %xmm0          # gamma
    movsd 32(%rax), %xmm1          # pressure
    mulsd %xmm0, %xmm1
    movsd (%rsp), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, 24(%rsp)          # z
    
    # a = (0.85 - b) / 0.10, clamped to [0, 1]
    movsd .LC_085(%rip), %xmm0
    movsd 16(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd .LC_01(%rip), %xmm1
    divsd %xmm1, %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    movsd .LC_1(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, 32(%rsp)          # a
    
    # f = 1.0
    movsd .LC_1(%rip), %xmm0
    movsd %xmm0, 40(%rsp)          # f
    
    # Check if Q(c+1, VELX) < Q(c, VELX)
    mov %r9, %rax
    add $1, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 8(%rax), %xmm0           # Q(c+1, VELX)
    
    mov %r9, %rbx
    imul $56, %rbx
    add %r13, %rbx
    movsd 8(%rbx), %xmm1           # Q(c, VELX)
    
    ucomisd %xmm1, %xmm0
    jae .Lflat_no_check
    
    # fz = (0.75 - z) / 0.50
    movsd .LC_075(%rip), %xmm0
    movsd 24(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd .LC_05(%rip), %xmm1
    divsd %xmm1, %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    movsd .LC_1(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, 44(%rsp)          # fz
    
    # f = max(a, fz)
    movsd 32(%rsp), %xmm0
    movsd 44(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 40(%rsp)
    
.Lflat_no_check:
    # f = min(f, 1.0)
    movsd 40(%rsp), %xmm0
    movsd .LC_1(%rip), %xmm1
    minsd %xmm1, %xmm0
    
    add $80, %rsp
    pop %rbx
    ret

# Reconstruct: qm at -160(%rbp), qp at -224(%rbp)
.Ldo_reconstruct:
    push %rbx
    sub $400, %rsp
    
    movsd -240(%rbp), %xmm15      # f (flattening)
    
    mov $0, %r10                  # v loop counter
    
.Lrecon_v_loop:
    cmp $7, %r10
    jge .Lrecon_done
    
    # Get stencil values s0..s4 for variable v
    mov %r9, %rax
    sub $2, %rax
    imul $56, %rax
    add %r13, %rax
    movsd (%rax, %r10, 8), %xmm0  # s0
    
    mov %r9, %rax
    sub $1, %rax
    imul $56, %rax
    add %r13, %rax
    movsd (%rax, %r10, 8), %xmm1  # s1
    
    mov %r9, %rax
    imul $56, %rax
    add %r13, %rax
    movsd (%rax, %r10, 8), %xmm2  # s2
    
    mov %r9, %rax
    add $1, %rax
    imul $56, %rax
    add %r13, %rax
    movsd (%rax, %r10, 8), %xmm3  # s3
    
    mov %r9, %rax
    add $2, %rax
    imul $56, %rax
    add %r13, %rax
    movsd (%rax, %r10, 8), %xmm4  # s4
    
    # Save on stack
    movsd %xmm0, (%rsp)
    movsd %xmm1, 8(%rsp)
    movsd %xmm2, 16(%rsp)
    movsd %xmm3, 24(%rsp)
    movsd %xmm4, 32(%rsp)
    
    # Compute cp1, cp2, cp3
    movsd (%rsp), %xmm5
    movsd .LC_2(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd 8(%rsp), %xmm6
    movsd .LC_m7(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd 16(%rsp), %xmm6
    movsd .LC_11(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd .LC_6(%rip), %xmm6
    divsd %xmm6, %xmm5
    movsd %xmm5, 40(%rsp)
    
    movsd 8(%rsp), %xmm5
    movsd .LC_m1(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd 16(%rsp), %xmm6
    movsd .LC_5(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd 24(%rsp), %xmm6
    movsd .LC_2(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd .LC_6(%rip), %xmm6
    divsd %xmm6, %xmm5
    movsd %xmm5, 48(%rsp)
    
    movsd 16(%rsp), %xmm5
    movsd .LC_2(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd 24(%rsp), %xmm6
    movsd .LC_5(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd 32(%rsp), %xmm6
    movsd .LC_m1(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd .LC_6(%rip), %xmm6
    divsd %xmm6, %xmm5
    movsd %xmm5, 56(%rsp)
    
    movsd (%rsp), %xmm5
    movsd .LC_m1(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd 8(%rsp), %xmm6
    movsd .LC_5(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd 16(%rsp), %xmm6
    movsd .LC_2(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd .LC_6(%rip), %xmm6
    divsd %xmm6, %xmm5
    movsd %xmm5, 64(%rsp)
    
    movsd 8(%rsp), %xmm5
    movsd .LC_2(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd 16(%rsp), %xmm6
    movsd .LC_5(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd 24(%rsp), %xmm6
    movsd .LC_m1(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd .LC_6(%rip), %xmm6
    divsd %xmm6, %xmm5
    movsd %xmm5, 72(%rsp)
    
    movsd 16(%rsp), %xmm5
    movsd .LC_11(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd 24(%rsp), %xmm6
    movsd .LC_m7(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd 32(%rsp), %xmm6
    movsd .LC_2(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd .LC_6(%rip), %xmm6
    divsd %xmm6, %xmm5
    movsd %xmm5, 80(%rsp)
    
    # Compute smoothness indicators b1, b2, b3
    movsd (%rsp), %xmm5
    movsd 8(%rsp), %xmm6
    movsd .LC_2(%rip), %xmm7
    mulsd %xmm7, %xmm6
    subsd %xmm6, %xmm5
    movsd 16(%rsp), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 88(%rsp)           # t1
    
    movsd (%rsp), %xmm6
    movsd 8(%rsp), %xmm7
    movsd .LC_4(%rip), %xmm8
    mulsd %xmm8, %xmm7
    subsd %xmm7, %xmm6
    movsd 16(%rsp), %xmm7
    movsd .LC_3(%rip), %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, 96(%rsp)           # u1
    
    movsd 88(%rsp), %xmm5
    mulsd %xmm5, %xmm5
    movsd .LC_13_12(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd 96(%rsp), %xmm6
    mulsd %xmm6, %xmm6
    movsd .LC_025(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 104(%rsp)          # b1
    
    movsd 8(%rsp), %xmm5
    movsd 16(%rsp), %xmm6
    movsd .LC_2(%rip), %xmm7
    mulsd %xmm7, %xmm6
    subsd %xmm6, %xmm5
    movsd 24(%rsp), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 88(%rsp)           # t2
    
    movsd 8(%rsp), %xmm6
    movsd 24(%rsp), %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm6, 96(%rsp)           # u2
    
    movsd 88(%rsp), %xmm5
    mulsd %xmm5, %xmm5
    movsd .LC_13_12(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd 96(%rsp), %xmm6
    mulsd %xmm6, %xmm6
    movsd .LC_025(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 112(%rsp)          # b2
    
    movsd 16(%rsp), %xmm5
    movsd 24(%rsp), %xmm6
    movsd .LC_2(%rip), %xmm7
    mulsd %xmm7, %xmm6
    subsd %xmm6, %xmm5
    movsd 32(%rsp), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 88(%rsp)           # t3
    
    movsd 16(%rsp), %xmm6
    movsd .LC_3(%rip), %xmm7
    mulsd %xmm7, %xmm6
    movsd 24(%rsp), %xmm7
    movsd .LC_4(%rip), %xmm8
    mulsd %xmm8, %xmm7
    subsd %xmm7, %xmm6
    movsd 32(%rsp), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, 96(%rsp)           # u3
    
    movsd 88(%rsp), %xmm5
    mulsd %xmm5, %xmm5
    movsd .LC_13_12(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd 96(%rsp), %xmm6
    mulsd %xmm6, %xmm6
    movsd .LC_025(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 120(%rsp)          # b3
    
    # tau = |b1 - b3|
    movsd 104(%rsp), %xmm5
    movsd 120(%rsp), %xmm6
    subsd %xmm6, %xmm5
    movapd %xmm5, %xmm6
    psrlq $63, %xmm6
    psllq $63, %xmm6
    pxor %xmm6, %xmm5
    psubq %xmm6, %xmm5
    movsd %xmm5, 128(%rsp)          # tau
    
    # b1 = 1 + tau / (b1 + 1e-36)
    movsd 104(%rsp), %xmm5
    movsd .LC_tiny_val(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd 128(%rsp), %xmm6
    divsd %xmm5, %xmm6
    movsd .LC_1(%rip), %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, 104(%rsp)
    
    # b2 = 1 + tau / (b2 + 1e-36)
    movsd 112(%rsp), %xmm5
    movsd .LC_tiny_val(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd 128(%rsp), %xmm6
    divsd %xmm5, %xmm6
    movsd .LC_1(%rip), %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, 112(%rsp)
    
    # b3 = 1 + tau / (b3 + 1e-36)
    movsd 120(%rsp), %xmm5
    movsd .LC_tiny_val(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd 128(%rsp), %xmm6
    divsd %xmm5, %xmm6
    movsd .LC_1(%rip), %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, 120(%rsp)
    
    # Compute weights and approximations
    # w1 = 0.1*b1, w2 = 0.6*b2, w3 = 0.3*b3
    movsd 104(%rsp), %xmm5
    movsd .LC_01(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd 112(%rsp), %xmm6
    movsd .LC_06(%rip), %xmm7
    mulsd %xmm7, %xmm6
    movsd 120(%rsp), %xmm7
    movsd .LC_03(%rip), %xmm8
    mulsd %xmm8, %xmm7
    movsd %xmm5, 136(%rsp)
    movsd %xmm6, 144(%rsp)
    movsd %xmm7, 152(%rsp)
    
    addsd %xmm6, %xmm5
    addsd %xmm7, %xmm5
    movsd %xmm5, 160(%rsp)          # sum
    
    # up = (w1*cp1 + w2*cp2 + w3*cp3) / sum
    movsd 136(%rsp), %xmm5
    movsd 40(%rsp), %xmm6
    mulsd %xmm6, %xmm5
    movsd 144(%rsp), %xmm6
    movsd 48(%rsp), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd 152(%rsp), %xmm6
    movsd 56(%rsp), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd 160(%rsp), %xmm6
    divsd %xmm6, %xmm5
    movsd %xmm5, 168(%rsp)          # up
    
    # w1 = 0.3*b1, w2 = 0.6*b2, w3 = 0.1*b3
    movsd 104(%rsp), %xmm5
    movsd .LC_03(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd 112(%rsp), %xmm6
    movsd .LC_06(%rip), %xmm7
    mulsd %xmm7, %xmm6
    movsd 120(%rsp), %xmm7
    movsd .LC_01(%rip), %xmm8
    mulsd %xmm8, %xmm7
    movsd %xmm5, 136(%rsp)
    movsd %xmm6, 144(%rsp)
    movsd %xmm7, 152(%rsp)
    
    addsd %xmm6, %xmm5
    addsd %xmm7, %xmm5
    movsd %xmm5, 160(%rsp)
    
    # um = (w1*cm1 + w2*cm2 + w3*cm3) / sum
    movsd 136(%rsp), %xmm5
    movsd 64(%rsp), %xmm6
    mulsd %xmm6, %xmm5
    movsd 144(%rsp), %xmm6
    movsd 72(%rsp), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd 152(%rsp), %xmm6
    movsd 80(%rsp), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd 160(%rsp), %xmm6
    divsd %xmm6, %xmm5
    movsd %xmm5, 176(%rsp)          # um
    
    # Apply flattening: um = f * um + (1-f) * s2
    movsd %xmm15, %xmm5            # f
    movsd 176(%rsp), %xmm6         # um
    mulsd %xmm5, %xmm6
    movsd .LC_1(%rip), %xmm7
    subsd %xmm5, %xmm7
    movsd 16(%rsp), %xmm8          # s2
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm6
    movsd %xmm6, 176(%rsp)
    
    # Apply flattening: up = f * up + (1-f) * s2
    movsd %xmm15, %xmm5            # f
    movsd 168(%rsp), %xmm6         # up
    mulsd %xmm5, %xmm6
    movsd .LC_1(%rip), %xmm7
    subsd %xmm5, %xmm7
    movsd 16(%rsp), %xmm8          # s2
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm6
    movsd %xmm6, 168(%rsp)
    
    # Check monotonicity: if (up - s2) * (s2 - um) <= 0, set um = up = s2
    movsd 168(%rsp), %xmm5
    movsd 16(%rsp), %xmm6
    subsd %xmm6, %xmm5             # up - s2
    movsd 16(%rsp), %xmm6
    movsd 176(%rsp), %xmm7
    subsd %xmm7, %xmm6             # s2 - um
    mulsd %xmm6, %xmm5
    xorpd %xmm6, %xmm6
    ucomisd %xmm6, %xmm5
    ja .Lno_mono_fix
    
    movsd 16(%rsp), %xmm5
    movsd %xmm5, 168(%rsp)
    movsd %xmm5, 176(%rsp)
    
.Lno_mono_fix:
    # Store um and up
    lea -160(%rbp), %rdi
    lea -224(%rbp), %rsi
    movsd 176(%rsp), %xmm0
    movsd %xmm0, (%rdi, %r10, 8)   # qm[v]
    movsd 168(%rsp), %xmm0
    movsd %xmm0, (%rsi, %r10, 8)   # qp[v]
    
    inc %r10
    jmp .Lrecon_v_loop
    
.Lrecon_done:
    # Clamp densities and pressures
    movsd -160(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -160(%rbp)
    
    movsd -224(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -224(%rbp)
    
    movsd -160(%rbp, 32), %xmm0
    movsd -24(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -160(%rbp, 32)
    
    movsd -224(%rbp, 32), %xmm0
    movsd -24(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -224(%rbp, 32)
    
    add $400, %rsp
    pop %rbx
    ret

# Riemann solver
.Ldo_riemann:
    push %rbx
    push %r10
    sub $160, %rsp
    
    # Input: prevp at -96(%rbp), qm at -160(%rbp), rax = flux ptr, r10 = hll flag
    lea -96(%rbp), %rsi            # prevp
    lea -160(%rbp), %rdi           # qm
    
    # m = min(prevp[DENS], prevp[PRES], qm[DENS], qm[PRES])
    movsd (%rsi), %xmm0            # prevp[DENS]
    movsd 32(%rsi), %xmm1          # prevp[PRES]
    minsd %xmm1, %xmm0
    
    movsd (%rdi), %xmm1            # qm[DENS]
    minsd %xmm1, %xmm0
    movsd 32(%rdi), %xmm1          # qm[PRES]
    minsd %xmm1, %xmm0
    
    movsd -8(%rbp), %xmm1          # tiny
    ucomisd %xmm1, %xmm0
    ja .Lnot_tiny_riem
    
    # Set flux to zero
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    jmp .Lriemann_done
    
.Lnot_tiny_riem:
    # cons(prevp, ul) at (%rsp)
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rsp)            # ul[0]
    
    movsd (%rsi), %xmm0
    movsd 8(%rsi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 8(%rsp)           # ul[1]
    
    movsd (%rsi), %xmm0
    movsd 16(%rsi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 16(%rsp)          # ul[2]
    
    movsd (%rsi), %xmm0
    movsd 24(%rsi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 24(%rsp)          # ul[3]
    
    movsd (%rsi), %xmm0
    movsd 8(%rsi), %xmm1
    movsd 16(%rsi), %xmm2
    movsd 24(%rsi), %xmm3
    mulsd %xmm1, %xmm1
    mulsd %xmm2, %xmm2
    mulsd %xmm3, %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    movsd .LC_05(%rip), %xmm2
    mulsd %xmm2, %xmm0
    mulsd %xmm0, %xmm1
    movsd 48(%rsi), %xmm0
    addsd %xmm0, %xmm1
    movsd %xmm1, 32(%rsp)          # ul[4]
    
    # cons(qm, ur) at 40(%rsp)
    movsd (%rdi), %xmm0
    movsd %xmm0, 40(%rsp)          # ur[0]
    
    movsd (%rdi), %xmm0
    movsd 8(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 48(%rsp)          # ur[1]
    
    movsd (%rdi), %xmm0
    movsd 16(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 56(%rsp)          # ur[2]
    
    movsd (%rdi), %xmm0
    movsd 24(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 64(%rsp)          # ur[3]
    
    movsd (%rdi), %xmm0
    movsd 8(%rdi), %xmm1
    movsd 16(%rdi), %xmm2
    movsd 24(%rdi), %xmm3
    mulsd %xmm1, %xmm1
    mulsd %xmm2, %xmm2
    mulsd %xmm3, %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    movsd .LC_05(%rip), %xmm2
    mulsd %xmm2, %xmm0
    mulsd %xmm0, %xmm1
    movsd 48(%rdi), %xmm0
    addsd %xmm0, %xmm1
    movsd %xmm1, 72(%rsp)          # ur[4]
    
    # phys(prevp, ul, fl) at 80(%rsp)
    movsd 8(%rsi), %xmm0           # un
    movsd %xmm0, 144(%rsp)
    
    movsd (%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 80(%rsp)          # fl[0]
    
    movsd 8(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd 32(%rsi), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 88(%rsp)          # fl[1]
    
    movsd 16(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 96(%rsp)          # fl[2]
    
    movsd 24(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 104(%rsp)         # fl[3]
    
    movsd 32(%rsp), %xmm1
    movsd 32(%rsi), %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 112(%rsp)         # fl[4]
    
    # phys(qm, ur, fr) at 120(%rsp)
    movsd 8(%rdi), %xmm0           # un
    movsd %xmm0, 152(%rsp)
    
    movsd 40(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 120(%rsp)         # fr[0]
    
    movsd 48(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd 32(%rdi), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 128(%rsp)         # fr[1]
    
    movsd 56(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 136(%rsp)         # fr[2]
    
    movsd 64(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 144(%rsp)         # fr[3] (overlap OK)
    
    movsd 72(%rsp), %xmm1
    movsd 32(%rdi), %xmm2
    addsd %xmm2, %xmm1
    movsd 152(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, 144(%rsp)         # fr[4] (overlap)
    
    # Use HLL: result in rax (flux pointer)
    # For now simplified: average of fl and fr
    movsd 80(%rsp), %xmm0
    movsd 120(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd .LC_05(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%rax)
    
    movsd 88(%rsp), %xmm0
    movsd 128(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd .LC_05(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 8(%rax)
    
    movsd 96(%rsp), %xmm0
    movsd 136(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd .LC_05(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 16(%rax)
    
    movsd 104(%rsp), %xmm0
    movsd 144(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd .LC_05(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 24(%rax)
    
    movsd 112(%rsp), %xmm0
    movsd 144(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd .LC_05(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 32(%rax)
    
.Lriemann_done:
    add $160, %rsp
    pop %r10
    pop %rbx
    ret

# Viscosity calculation
.Ldo_viscosity:
    push %rax
    sub $80, %rsp
    
    mov %r9, %rbx
    sub $1, %rbx
    imul $56, %rbx
    add %r13, %rbx                # rbx = &Q(c-1, 0)
    
    mov %r9, %rcx
    imul $56, %rcx
    add %r13, %rcx                # rcx = &Q(c, 0)
    
    # d = a[VELX] - b[VELX]
    movsd 8(%rbx), %xmm0
    movsd 8(%rcx), %xmm1
    subsd %xmm1, %xmm0
    
    # nu = cvisc * max(d, 0)
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    movsd -32(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%rsp)
    
    # Add viscous flux: nu * (ua - ub) to flux
    movsd (%rsp), %xmm14          # nu
    
    # cons(a, ua) at 8(%rsp)
    movsd (%rbx), %xmm0
    movsd %xmm0, 8(%rsp)
    
    movsd (%rbx), %xmm0
    movsd 8(%rbx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 16(%rsp)
    
    movsd (%rbx), %xmm0
    movsd 16(%rbx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 24(%rsp)
    
    movsd (%rbx), %xmm0
    movsd 24(%rbx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 32(%rsp)
    
    movsd (%rbx), %xmm0
    movsd 8(%rbx), %xmm1
    movsd 16(%rbx), %xmm2
    movsd 24(%rbx), %xmm3
    mulsd %xmm1, %xmm1
    mulsd %xmm2, %xmm2
    mulsd %xmm3, %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    movsd .LC_05(%rip), %xmm2
    mulsd %xmm2, %xmm0
    mulsd %xmm0, %xmm1
    movsd 48(%rbx), %xmm0
    addsd %xmm0, %xmm1
    movsd %xmm1, 40(%rsp)
    
    # cons(b, ub) at 48(%rsp)
    movsd (%rcx), %xmm0
    movsd %xmm0, 48(%rsp)
    
    movsd (%rcx), %xmm0
    movsd 8(%rcx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 56(%rsp)
    
    movsd (%rcx), %xmm0
    movsd 16(%rcx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 64(%rsp)
    
    movsd (%rcx), %xmm0
    movsd 24(%rcx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 72(%rsp)
    
    # Add viscous corrections to flux in %rax
    movsd 8(%rsp), %xmm0
    movsd 48(%rsp), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm14, %xmm0
    movsd (%rax), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rax)
    
    movsd 16(%rsp), %xmm0
    movsd 56(%rsp), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm14, %xmm0
    movsd 8(%rax), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 8(%rax)
    
    movsd 24(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm14, %xmm0
    movsd 16(%rax), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 16(%rax)
    
    movsd 32(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm14, %xmm0
    movsd 24(%rax), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 24(%rax)
    
    movsd 40(%rsp), %xmm0
    movsd 40(%rcx), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm14, %xmm0
    movsd 32(%rax), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 32(%rax)
    
    add $80, %rsp
    pop %rax
    ret

.section .rodata
.p2align 3
.LC_1:           .double 1.0
.LC_05:          .double 0.5
.LC_01:          .double 0.1
.LC_03:          .double 0.3
.LC_06:          .double 0.6
.LC_025:         .double 0.25
.LC_075:         .double 0.75
.LC_085:         .double 0.85
.LC_05_const:    .double 0.05
.LC_2:           .double 2.0
.LC_3:           .double 3.0
.LC_4:           .double 4.0
.LC_5:           .double 5.0
.LC_6:           .double 6.0
.LC_11:          .double 11.0
.LC_m1:          .double -1.0
.LC_m7:          .double -7.0
.LC_13_12:       .double 1.08333333333333
.LC_tiny_val:    .double 1.0e-36
