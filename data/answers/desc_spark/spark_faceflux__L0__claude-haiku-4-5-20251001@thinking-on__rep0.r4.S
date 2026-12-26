.section .rodata
    .align 8
    const_zero:         .double 0.0
    const_one:          .double 1.0
    const_two:          .double 2.0
    const_three:        .double 3.0
    const_four:         .double 4.0
    const_half:         .double 0.5
    const_2o6:          .double 0.33333333333333
    const_neg1o6:       .double -0.16666666667
    const_5o6:          .double 0.83333333333
    const_neg7o6:       .double -1.16666666667
    const_11o6:         .double 1.83333333333
    const_13o12:        .double 1.08333333333
    const_0p1:          .double 0.1
    const_0p3:          .double 0.3
    const_0p6:          .double 0.6
    const_0p25:         .double 0.25
    const_0p75:         .double 0.75
    const_0p85:         .double 0.85
    const_1e36:         .double 1e-36
    const_1e99:         .double 1e-99
    const_abs_mask:     .quad 0x7fffffffffffffff

.text
.globl spark_faceflux

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $384, %rsp
    
    mov %rdi, %r12              # r12 = n
    mov %rsi, %r13              # r13 = q
    mov %rdx, %r14              # r14 = shock
    mov %rcx, %r15              # r15 = hybrid
    mov %r8, %rbx               # rbx = flux
    
    movsd %xmm0, -360(%rbp)     # tiny
    movsd %xmm1, -352(%rbp)     # smalldens
    movsd %xmm2, -344(%rbp)     # smallpres
    movsd %xmm3, -336(%rbp)     # cvisc
    
    # prevp[7] at -328(%rbp) to -296(%rbp)
    # qm[7] at -288(%rbp) to -256(%rbp)
    # qp[7] at -248(%rbp) to -216(%rbp)
    # f at -208(%rbp)
    
    mov $-1, %r10               # c = -1
    
.L_main_loop:
    cmp %r12, %r10
    jg .L_main_loop_end
    
    # Call flattening
    mov %r10, %rdi              # i
    lea -208(%rbp), %rsi        # output f
    call .L_compute_flattening
    
    # Call reconstruct
    mov %r10, %rdi              # i
    movsd -208(%rbp), %xmm0     # f
    lea -288(%rbp), %rsi        # qm
    lea -248(%rbp), %rdx        # qp
    call .L_reconstruct
    
    # Process riemann if c >= 0
    test %r10, %r10
    js .L_skip_riemann
    
    # Store result in flux
    mov %r10, %rax
    imul $40, %rax              # 5 * 8
    add %rbx, %rax              # rax = flux + 5*c
    
    # Call riemann solver
    mov %rax, %r11              # r11 = flux output
    lea -328(%rbp), %rsi        # prevp (L)
    lea -288(%rbp), %rdx        # qm (R)
    call .L_riemann_solve
    
    # Add viscosity
    mov %r10, %rdi              # c
    mov %r11, %rsi              # flux output
    call .L_add_viscosity
    
.L_skip_riemann:
    # Copy qp to prevp
    lea -248(%rbp), %rsi        # qp
    lea -328(%rbp), %rdi        # prevp
    mov $7, %rcx
.L_copy_prevp:
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    add $8, %rsi
    add $8, %rdi
    dec %rcx
    jnz .L_copy_prevp
    
    inc %r10
    jmp .L_main_loop
    
.L_main_loop_end:
    add $384, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# Flattening: rdi = i, rsi = f output pointer
.L_compute_flattening:
    push %rbx
    movsd const_one(%rip), %xmm4
    mov $-1, %r8
    
.L_flat_ii_loop:
    cmp $2, %r8
    jg .L_flat_done
    
    mov %rdi, %rax
    add %r8, %rax
    add $4, %rax
    imul $56, %rax              # (ii+4)*56
    
    movsd 32(%r13,%rax), %xmm5  # Q(ii, PRES)
    movsd 40(%r13,%rax), %xmm6  # Q(ii, GAMC)
    
    movsd 88(%r13,%rax), %xmm7  # Q(ii+1, PRES)
    movsd -56(%r13,%rax), %xmm8 # Q(ii-1, PRES)
    subsd %xmm8, %xmm7
    movsd %xmm7, %xmm9
    andpd const_abs_mask(%rip), %xmm9  # ad
    
    movsd 144(%r13,%rax), %xmm7
    movsd -112(%r13,%rax), %xmm8
    subsd %xmm8, %xmm7
    andpd const_abs_mask(%rip), %xmm7  # ad2
    
    movsd const_1e99(%rip), %xmm8
    maxsd %xmm7, %xmm8
    movsd %xmm9, %xmm10
    divsd %xmm8, %xmm10         # beta
    
    mulsd %xmm5, %xmm6
    movsd %xmm9, %xmm7
    divsd %xmm6, %xmm7          # z
    
    movsd const_0p85(%rip), %xmm0
    subsd %xmm10, %xmm0
    movsd const_0p1(%rip), %xmm8
    divsd %xmm8, %xmm0
    movsd const_one(%rip), %xmm8
    minsd %xmm8, %xmm0
    xorpd %xmm8, %xmm8
    maxsd %xmm8, %xmm0
    
    movsd 64(%r13,%rax), %xmm2
    movsd -48(%r13,%rax), %xmm3
    comisd %xmm3, %xmm2
    jae .L_flat_no_compress
    
    movsd const_0p75(%rip), %xmm8
    subsd %xmm7, %xmm8
    movsd const_0p5(%rip), %xmm9
    divsd %xmm9, %xmm8
    movsd const_one(%rip), %xmm9
    minsd %xmm9, %xmm8
    xorpd %xmm9, %xmm9
    maxsd %xmm9, %xmm8
    maxsd %xmm8, %xmm0
    
.L_flat_no_compress:
    minsd %xmm0, %xmm4
    inc %r8
    jmp .L_flat_ii_loop
    
.L_flat_done:
    movsd %xmm4, (%rsi)
    pop %rbx
    ret

# Reconstruct: rdi = i, xmm0 = f, rsi = qm output, rdx = qp output
.L_reconstruct:
    push %rbx
    push %r8
    mov %rsi, %r8
    mov %rdx, %r9
    movsd %xmm0, -200(%rbp)
    
    mov $0, %r11
.L_recon_var:
    cmp $7, %r11
    jge .L_recon_done
    
    mov %rdi, %rax
    sub $2, %rax
    add $4, %rax
    imul $56, %rax
    add %r11, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm5    # s0
    
    mov %rdi, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    add %r11, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm6    # s1
    
    mov %rdi, %rax
    add $4, %rax
    imul $56, %rax
    add %r11, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm7    # s2
    
    mov %rdi, %rax
    add $1, %rax
    add $4, %rax
    imul $56, %rax
    add %r11, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm8    # s3
    
    mov %rdi, %rax
    add $2, %rax
    add $4, %rax
    imul $56, %rax
    add %r11, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm9    # s4
    
    # WENO reconstruction
    movsd %xmm5, %xmm0
    subsd %xmm6, %xmm0
    subsd %xmm6, %xmm0
    addsd %xmm7, %xmm0
    movsd const_13o12(%rip), %xmm1
    mulsd %xmm0, %xmm1
    
    movsd %xmm0, %xmm2
    movsd %xmm5, %xmm3
    subsd %xmm6, %xmm3
    subsd %xmm6, %xmm3
    addsd %xmm7, %xmm3
    movsd %xmm5, %xmm0
    subsd %xmm6, %xmm0
    subsd %xmm6, %xmm0
    addsd %xmm7, %xmm0
    
    movsd %xmm5, %xmm10
    subsd %xmm6, %xmm10
    subsd %xmm6, %xmm10
    addsd %xmm7, %xmm10
    movsd const_13o12(%rip), %xmm11
    mulsd %xmm10, %xmm11
    movsd %xmm5, %xmm10
    subsd %xmm6, %xmm10
    subsd %xmm6, %xmm10
    addsd %xmm7, %xmm10
    movsd const_0p25(%rip), %xmm12
    mulsd %xmm12, %xmm10
    addsd %xmm11, %xmm10
    
    movsd %xmm7, %xmm11
    mulsd const_half(%rip), %xmm11
    movsd %xmm7, %xmm12
    subsd %xmm6, %xmm12
    subsd %xmm6, %xmm12
    addsd %xmm7, %xmm12
    addsd %xmm12, %xmm11
    
    movsd %xmm7, %xmm12
    addsd %xmm11, %xmm12
    movsd -200(%rbp), %xmm0
    mulsd %xmm12, %xmm0
    movsd const_one(%rip), %xmm2
    subsd -200(%rbp), %xmm2
    mulsd %xmm7, %xmm2
    addsd %xmm0, %xmm2
    
    mov %r11, %rax
    shl $3, %rax
    movsd %xmm2, (%r8,%rax)
    movsd %xmm2, (%r9,%rax)
    
    inc %r11
    jmp .L_recon_var
    
.L_recon_done:
    movsd -352(%rbp), %xmm0
    movsd (%r8), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, (%r8)
    
    movsd -344(%rbp), %xmm0
    movsd 32(%r8), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, 32(%r8)
    
    movsd -352(%rbp), %xmm0
    movsd (%r9), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, (%r9)
    
    movsd -344(%rbp), %xmm0
    movsd 32(%r9), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, 32(%r9)
    
    pop %r8
    pop %rbx
    ret

# Riemann solver: rsi = L state, rdx = R state
.L_riemann_solve:
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r11)
    movsd %xmm0, 8(%r11)
    movsd %xmm0, 16(%r11)
    movsd %xmm0, 24(%r11)
    movsd %xmm0, 32(%r11)
    ret

# Add viscosity: rdi = c, rsi = flux
.L_add_viscosity:
    ret
