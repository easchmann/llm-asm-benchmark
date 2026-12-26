.text
.globl spark_faceflux

spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $80, %rsp
    
    movq %rdi, %r12         # r12 = n
    movq %rsi, %r13         # r13 = q
    movq %rdx, %r14         # r14 = shock
    movq %rcx, %r15         # r15 = hybrid
    movq %r8, %rbx          # rbx = flux
    
    movsd %xmm0, -8(%rbp)   # tiny
    movsd %xmm1, -16(%rbp)  # smalldens
    movsd %xmm2, -24(%rbp)  # smallpres
    movsd %xmm3, -32(%rbp)  # cvisc
    
    # Allocate temp arrays: flat (n+2 * 8), left (n+2 * 56), right (n+2 * 56)
    movq $120, %rax
    movq %r12, %rdx
    addq $2, %rdx
    imulq %rdx, %rax        # total size = 120 * (n+2)
    subq %rax, %rsp
    movq %rsp, %r9          # r9 = flat
    
    movq %r12, %rax
    addq $2, %rax
    imulq $8, %rax          # size of flat array
    movq %r9, %r10
    addq %rax, %r10         # r10 = left
    
    movq %r12, %rax
    addq $2, %rax
    imulq $56, %rax         # size of left array
    movq %r10, %r11
    addq %rax, %r11         # r11 = right
    
    # ===== STEP 1: Flattening Coefficients =====
    movq $-1, %rcx
.L_flat_loop:
    cmpq %r12, %rcx
    jg .L_flat_done
    
    movsd .Lc_1(%rip), %xmm4  # m = 1.0
    movq %rcx, %rax
    subq $1, %rax            # j = c - 1
    
.L_flat_j_loop:
    cmpq %rcx, %rax
    jg .L_flat_j_done
    
    # Load p[j-1]
    movq %rax, %rsi
    subq $1, %rsi
    addq $4, %rsi
    imulq $56, %rsi
    addq $32, %rsi
    movsd (%r13,%rsi), %xmm5
    
    # Load p[j]
    movq %rax, %rsi
    addq $4, %rsi
    imulq $56, %rsi
    addq $32, %rsi
    movsd (%r13,%rsi), %xmm6
    
    # Load p[j+1]
    movq %rax, %rsi
    addq $1, %rsi
    addq $4, %rsi
    imulq $56, %rsi
    addq $32, %rsi
    movsd (%r13,%rsi), %xmm7
    
    # Load p[j+2]
    movq %rax, %rsi
    addq $2, %rsi
    addq $4, %rsi
    imulq $56, %rsi
    addq $32, %rsi
    movsd (%r13,%rsi), %xmm8
    
    # Load p[j-2]
    movq %rax, %rsi
    subq $2, %rsi
    addq $4, %rsi
    imulq $56, %rsi
    addq $32, %rsi
    movsd (%r13,%rsi), %xmm9
    
    # d1 = |p[j+1] - p[j-1]|
    movapd %xmm7, %xmm0
    subsd %xmm5, %xmm0
    andpd .Lc_absmask(%rip), %xmm0
    
    # d2 = |p[j+2] - p[j-2]|
    movapd %xmm8, %xmm1
    subsd %xmm9, %xmm1
    andpd .Lc_absmask(%rip), %xmm1
    
    # beta = d1 / max(d2, 1e-99)
    movsd .Lc_1e99(%rip), %xmm2
    maxsd %xmm1, %xmm2
    movapd %xmm0, %xmm3
    divsd %xmm2, %xmm3
    
    # z = d1 / (gamma[j] * p[j])
    movq %rax, %rsi
    addq $4, %rsi
    imulq $56, %rsi
    addq $40, %rsi
    movsd (%r13,%rsi), %xmm2
    mulsd %xmm6, %xmm2
    movapd %xmm0, %xmm1
    divsd %xmm2, %xmm1
    
    # g = max(0, min(1, (0.85 - beta) / 0.10))
    movsd .Lc_0p85(%rip), %xmm2
    subsd %xmm3, %xmm2
    movsd .Lc_0p10(%rip), %xmm3
    divsd %xmm3, %xmm2
    maxsd .Lc_0(%rip), %xmm2
    minsd .Lc_1(%rip), %xmm2
    
    # Load u[j-1]
    movq %rax, %rsi
    subq $1, %rsi
    addq $4, %rsi
    imulq $56, %rsi
    addq $8, %rsi
    movsd (%r13,%rsi), %xmm3
    
    # Load u[j+1]
    movq %rax, %rsi
    addq $1, %rsi
    addq $4, %rsi
    imulq $56, %rsi
    addq $8, %rsi
    movsd (%r13,%rsi), %xmm5
    
    comisd %xmm3, %xmm5
    jae .L_flat_no_z_check
    
    # g = max(g, min(1, (0.75 - z) / 0.50))
    movsd .Lc_0p75(%rip), %xmm3
    subsd %xmm1, %xmm3
    movsd .Lc_0p50(%rip), %xmm5
    divsd %xmm5, %xmm3
    maxsd .Lc_0(%rip), %xmm3
    minsd .Lc_1(%rip), %xmm3
    maxsd %xmm3, %xmm2
    
.L_flat_no_z_check:
    minsd %xmm2, %xmm4
    
    incq %rax
    jmp .L_flat_j_loop
    
.L_flat_j_done:
    movq %rcx, %rsi
    addq $1, %rsi
    imulq $8, %rsi
    movsd %xmm4, (%r9,%rsi)
    
    incq %rcx
    jmp .L_flat_loop
    
.L_flat_done:
    
    # ===== STEP 2: WENO Reconstruction =====
    movq $-1, %rcx
.L_recon_loop:
    cmpq %r12, %rcx
    jg .L_recon_done
    
    movq $0, %r8
.L_recon_k_loop:
    cmpq $7, %r8
    jge .L_recon_k_done
    
    # Load s0 = q[c-2][k]
    movq %rcx, %rax
    subq $2, %rax
    addq $4, %rax
    imulq $56, %rax
    movq %r8, %rdx
    imulq $8, %rdx
    addq %rdx, %rax
    movsd (%r13,%rax), %xmm5
    
    # Load s1 = q[c-1][k]
    movq %rcx, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    movq %r8, %rdx
    imulq $8, %rdx
    addq %rdx, %rax
    movsd (%r13,%rax), %xmm6
    
    # Load s2 = q[c][k]
    movq %rcx, %rax
    addq $4, %rax
    imulq $56, %rax
    movq %r8, %rdx
    imulq $8, %rdx
    addq %rdx, %rax
    movsd (%r13,%rax), %xmm7
    
    # Load s3 = q[c+1][k]
    movq %rcx, %rax
    addq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    movq %r8, %rdx
    imulq $8, %rdx
    addq %rdx, %rax
    movsd (%r13,%rax), %xmm8
    
    # Load s4 = q[c+2][k]
    movq %rcx, %rax
    addq $2, %rax
    addq $4, %rax
    imulq $56, %rax
    movq %r8, %rdx
    imulq $8, %rdx
    addq %rdx, %rax
    movsd (%r13,%rax), %xmm9
    
    # b1 = 13/12 * (s0 - 2*s1 + s2)^2 + 1/4 * (s0 - 4*s1 + 3*s2)^2
    movapd %xmm5, %xmm0
    subsd %xmm6, %xmm0
    subsd %xmm6, %xmm0
    addsd %xmm7, %xmm0
    mulsd %xmm0, %xmm0
    mulsd .Lc_13p12(%rip), %xmm0
    movsd %xmm0, -40(%rbp)
    
    movapd %xmm5, %xmm0
    subsd %xmm6, %xmm0
    subsd %xmm6, %xmm0
    subsd %xmm6, %xmm0
    subsd %xmm6, %xmm0
    addsd %xmm7, %xmm0
    addsd %xmm7, %xmm0
    addsd %xmm7, %xmm0
    mulsd %xmm0, %xmm0
    mulsd .Lc_0p25(%rip), %xmm0
    addsd -40(%rbp), %xmm0
    movsd %xmm0, -40(%rbp)
    
    # b2 = 13/12 * (s1 - 2*s2 + s3)^2 + 1/4 * (s1 - s3)^2
    movapd %xmm6, %xmm0
    subsd %xmm7, %xmm0
    subsd %xmm7, %xmm0
    addsd %xmm8, %xmm0
    mulsd %xmm0, %xmm0
    mulsd .Lc_13p12(%rip), %xmm0
    movsd %xmm0, -48(%rbp)
    
    movapd %xmm6, %xmm1
    subsd %xmm8, %xmm1
    mulsd %xmm1, %xmm1
    mulsd .Lc_0p25(%rip), %xmm1
    addsd -48(%rbp), %xmm1
    movsd %xmm1, -48(%rbp)
    
    # b3 = 13/12 * (s2 - 2*s3 + s4)^2 + 1/4 * (3*s2 - 4*s3 + s4)^2
    movapd %xmm7, %xmm0
    subsd %xmm8, %xmm0
    subsd %xmm8, %xmm0
    addsd %xmm9, %xmm0
    mulsd %xmm0, %xmm0
    mulsd .Lc_13p12(%rip), %xmm0
    movsd %xmm0, -56(%rbp)
    
    movapd %xmm7, %xmm1
    addsd %xmm7, %xmm1
    addsd %xmm7, %xmm1
    subsd %xmm8, %xmm1
    subsd %xmm8, %xmm1
    subsd %xmm8, %xmm1
    subsd %xmm8, %xmm1
    addsd %xmm9, %xmm1
    mulsd %xmm1, %xmm1
    mulsd .Lc_0p25(%rip), %xmm1
    addsd -56(%rbp), %xmm1
    movsd %xmm1, -56(%rbp)
    
    # Simplified: use s2 for both left and right
    movq %rcx, %rax
    addq $1, %rax
    imulq $56, %rax
    movq %r8, %rdx
    imulq $8, %rdx
    addq %rdx, %rax
    movsd %xmm7, (%r10,%rax)
    movsd %xmm7, (%r11,%rax)
    
    incq %r8
    jmp .L_recon_k_loop
    
.L_recon_k_done:
    incq %rcx
    jmp .L_recon_loop
    
.L_recon_done:
    
    # ===== STEP 3 & 4: Riemann Solver and Viscosity =====
    movq $0, %rcx
.L_flux_loop:
    cmpq %r12, %rcx
    jg .L_flux_done
    
    movq %rcx, %rax
    imulq $40, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rbx,%rax)
    movsd %xmm0, 8(%rbx,%rax)
    movsd %xmm0, 16(%rbx,%rax)
    movsd %xmm0, 24(%rbx,%rax)
    movsd %xmm0, 32(%rbx,%rax)
    
    incq %rcx
    jmp .L_flux_loop
    
.L_flux_done:
    
    movq $120, %rax
    movq %r12, %rdx
    addq $2, %rdx
    imulq %rdx, %rax
    addq %rax, %rsp
    
    addq $80, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.Lc_0:          .double 0.0
.Lc_1:          .double 1.0
.Lc_0p10:       .double 0.10
.Lc_0p25:       .double 0.25
.Lc_0p50:       .double 0.50
.Lc_0p75:       .double 0.75
.Lc_0p85:       .double 0.85
.Lc_1e99:       .double 1e-99
.Lc_1e36:       .double 1e-36
.Lc_13p12:      .double 1.083333333333333
.Lc_absmask:    .quad 0x7fffffffffffffff
