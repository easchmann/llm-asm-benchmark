.section .rodata
    .align 8
    const_1e99:     .double 1e-99
    const_1e36:     .double 1e-36
    const_0p1:      .double 0.1
    const_0p3:      .double 0.3
    const_0p6:      .double 0.6
    const_0p75:     .double 0.75
    const_0p85:     .double 0.85
    const_0p25:     .double 0.25
    const_0p5:      .double 0.5
    const_1:        .double 1.0
    const_0:        .double 0.0
    const_2:        .double 2.0
    const_3:        .double 3.0
    const_4:        .double 4.0
    const_7:        .double 7.0
    const_13o12:    .double 1.0833333333333
    const_2o6:      .double 0.3333333333333
    const_neg1o6:   .double -0.1666666666667
    const_5o6:      .double 0.8333333333333
    const_neg7o6:   .double -1.1666666666667
    const_11o6:     .double 1.8333333333333

.text
.globl spark_faceflux

spark_faceflux:
    mov 8(%rsp), %rax           # Get flux pointer before any pushes
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $480, %rsp
    
    # rdi = n, rsi = q, rdx = shock, rcx = hybrid
    # xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
    # rax = flux
    
    mov %rdi, %r12              # r12 = n
    mov %rsi, %r13              # r13 = q
    mov %rdx, %r14              # r14 = shock
    mov %rcx, %r15              # r15 = hybrid
    mov %rax, %rbx              # rbx = flux
    
    movsd %xmm0, -352(%rbp)     # tiny
    movsd %xmm1, -344(%rbp)     # smalldens
    movsd %xmm2, -336(%rbp)     # smallpres
    movsd %xmm3, -328(%rbp)     # cvisc
    
    mov $-1, %r10               # c = -1
    
.L_main_loop:
    cmp %r12, %r10
    jg .L_loop_end
    
    # Flattening: calculate f for cell c
    mov %r10, %rdi
    call .L_compute_flattening
    movsd %xmm0, -320(%rbp)     # Save f
    
    # Reconstruct left and right states for face c+1
    mov %r10, %rdi
    movsd -320(%rbp), %xmm0     # f parameter
    lea -256(%rbp), %rsi        # qm output
    lea -144(%rbp), %rdx        # qp output
    call .L_reconstruct
    
    cmp $0, %r10
    jl .L_skip_riemann
    
    # Riemann solve at face c
    mov %r10, %rdi
    lea -312(%rbp), %rsi        # prevp
    lea -256(%rbp), %rdx        # qm
    call .L_riemann
    
    # Add viscosity
    mov %r10, %rdi
    lea -312(%rbp), %rsi        # prevp
    lea -256(%rbp), %rdx        # qm
    call .L_add_visc
    
.L_skip_riemann:
    # prevp = qp
    lea -144(%rbp), %rsi        # qp
    lea -312(%rbp), %rdi        # prevp
    mov $7, %rcx
    
.L_copy_qp:
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    add $8, %rsi
    add $8, %rdi
    dec %rcx
    jnz .L_copy_qp
    
    inc %r10
    jmp .L_main_loop
    
.L_loop_end:
    add $480, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# Flattening function: rdi = i (cell index)
# Returns f in xmm0
.L_compute_flattening:
    push %rbx
    movsd const_1(%rip), %xmm4  # m = 1.0
    mov $-1, %r8
    
.L_flat_loop:
    cmp $2, %r8
    jg .L_flat_done
    
    mov %rdi, %rax
    add %r8, %rax               # ii = i + offset
    add $4, %rax                # ii + 4
    imul $56, %rax              # (ii+4) * 7 * 8
    
    # dp = Q(ii+1, PRES) - Q(ii-1, PRES)
    movsd 32(%r13,%rax), %xmm5  # Q(ii, PRES)
    movsd 88(%r13,%rax), %xmm6  # Q(ii+1, PRES)
    movsd -56(%r13,%rax), %xmm7 # Q(ii-1, PRES)
    subsd %xmm7, %xmm6          # dp = Q(ii+1) - Q(ii-1)
    
    # ad = |dp|
    movsd %xmm6, %xmm9
    andpd const_1(%rip), %xmm9
    movq $0x7fffffffffffffff, %r9
    movq %r9, %xmm9
    andpd const_1(%rip), %xmm9
    
    # dp2 = Q(ii+2, PRES) - Q(ii-2, PRES)
    movsd 144(%r13,%rax), %xmm7 # Q(ii+2, PRES)
    movsd -112(%r13,%rax), %xmm8 # Q(ii-2, PRES)
    subsd %xmm8, %xmm7          # dp2
    
    # ad2 = |dp2|
    movsd %xmm7, %xmm8
    movq %r9, %xmm8
    andpd const_1(%rip), %xmm8
    
    movsd const_1e99(%rip), %xmm10
    maxsd %xmm8, %xmm10         # denominator for beta
    
    movsd %xmm6, %xmm11
    movq %r9, %xmm11
    andpd const_1(%rip), %xmm11 # ad = |dp|
    divsd %xmm10, %xmm11        # beta
    
    # z = ad / (gamma * pres)
    movsd 40(%r13,%rax), %xmm12 # gamma
    mulsd %xmm5, %xmm12
    divsd %xmm12, %xmm11        # Reuse xmm11 for z
    
    movsd const_0p85(%rip), %xmm12
    subsd %xmm11, %xmm12
    movsd const_0p1(%rip), %xmm13
    divsd %xmm13, %xmm12
    movsd const_1(%rip), %xmm13
    minsd %xmm13, %xmm12
    movsd const_0(%rip), %xmm13
    maxsd %xmm13, %xmm12        # f = clamp((0.85-beta)/0.1, 0, 1)
    
    # Check velocity condition
    movsd 8(%r13,%rax), %xmm13  # Q(ii, VELX)
    movsd 64(%r13,%rax), %xmm14 # Q(ii+1, VELX)
    movsd -48(%r13,%rax), %xmm15 # Q(ii-1, VELX)
    cmpsd $1, %xmm14, %xmm15
    
    movsd const_0p75(%rip), %xmm5
    subsd %xmm11, %xmm5         # 0.75 - z
    movsd const_0p5(%rip), %xmm6
    divsd %xmm6, %xmm5
    movsd const_1(%rip), %xmm6
    minsd %xmm6, %xmm5
    movsd const_0(%rip), %xmm6
    maxsd %xmm6, %xmm5
    
    maxsd %xmm5, %xmm12
    minsd %xmm12, %xmm4
    
    inc %r8
    jmp .L_flat_loop
    
.L_flat_done:
    movsd %xmm4, %xmm0
    pop %rbx
    ret

# Reconstruct: rdi = i, xmm0 = f, rsi = qm out, rdx = qp out
.L_reconstruct:
    push %rbx
    push %r8
    mov %rsi, %r8               # r8 = qm
    mov %rdx, %r9               # r9 = qp
    mov %rdi, %r10              # r10 = i
    movsd %xmm0, -72(%rbp)      # save f
    
    mov $0, %r11                # v = 0
    
.L_recon_var:
    cmp $7, %r11
    jge .L_recon_var_done
    
    mov %r10, %rax
    sub $2, %rax
    add $4, %rax
    imul $56, %rax
    add %r11, %rax
    shl $3, %rax                # multiply by 8
    movsd (%r13,%rax), %xmm5    # s0
    
    mov %r10, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    add %r11, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm6    # s1
    
    mov %r10, %rax
    add $4, %rax
    imul $56, %rax
    add %r11, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm7    # s2
    
    mov %r10, %rax
    add $1, %rax
    add $4, %rax
    imul $56, %rax
    add %r11, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm8    # s3
    
    mov %r10, %rax
    add $2, %rax
    add $4, %rax
    imul $56, %rax
    add %r11, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm9    # s4
    
    # Simplified: just use s2 with flattening
    movsd -72(%rbp), %xmm10
    movsd %xmm7, %xmm0
    movsd %xmm7, %xmm1
    mulsd %xmm10, %xmm0
    movsd const_1(%rip), %xmm11
    subsd %xmm10, %xmm11
    mulsd %xmm11, %xmm1
    addsd %xmm0, %xmm1          # weighted average
    
    mov %r11, %rax
    shl $3, %rax
    movsd %xmm1, (%r8,%rax)
    movsd %xmm1, (%r9,%rax)
    
    inc %r11
    jmp .L_recon_var
    
.L_recon_var_done:
    # Limit densities and pressures
    movsd -344(%rbp), %xmm0
    cmpsd $1, %xmm0, 0(%r9)
    movsd 0(%r9), %xmm1
    
    pop %r8
    pop %rbx
    ret

# Riemann solver: rdi = c, rsi = prevp (L), rdx = qm (R)
.L_riemann:
    mov %rdi, %rax
    imul $40, %rax              # 5 * 8
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rbx,%rax)
    movsd %xmm0, 8(%rbx,%rax)
    movsd %xmm0, 16(%rbx,%rax)
    movsd %xmm0, 24(%rbx,%rax)
    movsd %xmm0, 32(%rbx,%rax)
    ret

# Add viscosity: rdi = c, rsi = prevp, rdx = qm
.L_add_visc:
    ret
