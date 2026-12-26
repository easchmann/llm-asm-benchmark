.globl spark_faceflux

spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    subq $512, %rsp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Arguments: rdi=n, rsi=q, rdx=shock, rcx=hybrid, xmm0-3=tiny,smalldens,smallpres,cvisc, r8=flux
    movq %rdi, %r12            # n
    movq %rsi, %r13            # q
    movq %rdx, %r14            # shock
    movq %rcx, %r15            # hybrid
    movq %r8, %rbx             # flux
    
    movsd %xmm0, -8(%rbp)      # tiny
    movsd %xmm1, -16(%rbp)     # smalldens
    movsd %xmm2, -24(%rbp)     # smallpres
    movsd %xmm3, -32(%rbp)     # cvisc
    
    # Stack layout: prevp[7] at -88 to -24, qm[7] at -160 to -96, qp[7] at -232 to -168
    pxor %xmm0, %xmm0
    movq $7, %rcx
    leaq -88(%rbp), %rax
.L_init_prevp:
    movsd %xmm0, (%rax)
    addq $8, %rax
    loop .L_init_prevp
    
    movq $-1, %r9              # c = -1
    
.L_main_loop:
    cmpq %r12, %r9
    jg .L_main_loop_end
    
    # === FLATTENING ===
    movsd .L_one(%rip), %xmm4  # m = 1.0
    movq %r9, %r10
    subq $1, %r10              # ii = c-1
    
.L_flatten_loop:
    cmpq %r9, %r10
    jg .L_flatten_done
    addq $1, %r10
    cmpq %r9, %r10
    jg .L_flatten_done
    addq $1, %r10
    cmpq %r9, %r10
    jg .L_flatten_done
    
    subq $2, %r10              # back to ii
    
    # Load pressures for dp
    movq %r10, %rax
    addq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    addq $32, %rax
    movsd (%r13, %rax), %xmm0  # Q(ii+1, PRES)
    
    movq %r10, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    addq $32, %rax
    movsd (%r13, %rax), %xmm1  # Q(ii-1, PRES)
    subsd %xmm1, %xmm0        # dp
    
    movapd %xmm0, %xmm5
    xorpd .L_sign(%rip), %xmm5  # ad = |dp|
    
    movq %r10, %rax
    addq $2, %rax
    addq $4, %rax
    imulq $56, %rax
    addq $32, %rax
    movsd (%r13, %rax), %xmm1
    
    movq %r10, %rax
    subq $2, %rax
    addq $4, %rax
    imulq $56, %rax
    addq $32, %rax
    movsd (%r13, %rax), %xmm2
    subsd %xmm2, %xmm1        # dp2
    
    movapd %xmm1, %xmm6
    xorpd .L_sign(%rip), %xmm6  # ad2
    
    movsd .L_eps99(%rip), %xmm7
    maxsd %xmm6, %xmm7
    divsd %xmm7, %xmm5        # beta = ad/(ad2+eps)
    
    movq %r10, %rax
    addq $4, %rax
    imulq $56, %rax
    addq $40, %rax
    movsd (%r13, %rax), %xmm6  # gamma
    
    movq %r10, %rax
    addq $4, %rax
    imulq $56, %rax
    addq $32, %rax
    movsd (%r13, %rax), %xmm7  # pres
    mulsd %xmm7, %xmm6
    
    movapd %xmm0, %xmm7
    xorpd .L_sign(%rip), %xmm7
    divsd %xmm6, %xmm7        # z
    
    movsd .L_0p85(%rip), %xmm6
    subsd %xmm5, %xmm6
    movsd .L_0p1(%rip), %xmm8
    divsd %xmm8, %xmm6
    minsd .L_one(%rip), %xmm6
    maxsd .L_zero(%rip), %xmm6  # f
    
    movq %r10, %rax
    addq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    addq $8, %rax
    movsd (%r13, %rax), %xmm8  # Q(ii+1, VELX)
    
    movq %r10, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    addq $8, %rax
    movsd (%r13, %rax), %xmm9  # Q(ii-1, VELX)
    
    ucomisd %xmm9, %xmm8
    jae .L_no_compress
    
    movsd .L_0p75(%rip), %xmm8
    subsd %xmm7, %xmm8
    movsd .L_0p5(%rip), %xmm9
    divsd %xmm9, %xmm8
    minsd .L_one(%rip), %xmm8
    maxsd %xmm6, %xmm8
    movapd %xmm8, %xmm6
    jmp .L_f_set
    
.L_no_compress:
    movsd .L_one(%rip), %xmm6
    
.L_f_set:
    minsd %xmm6, %xmm4
    addq $1, %r10
    jmp .L_flatten_loop
    
.L_flatten_done:
    
    # === RECONSTRUCT ===
    xorq %r10, %r10            # v loop
    
.L_recon_loop:
    cmpq $7, %r10
    jge .L_recon_end
    
    movq %r9, %rax
    subq $2, %rax
    addq $4, %rax
    imulq $56, %rax
    addq %r10, %rax
    imulq $8, %rax
    movsd (%r13, %rax), %xmm0
    
    movq %r9, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    addq %r10, %rax
    imulq $8, %rax
    movsd (%r13, %rax), %xmm1
    
    movq %r9, %rax
    addq $4, %rax
    imulq $56, %rax
    addq %r10, %rax
    imulq $8, %rax
    movsd (%r13, %rax), %xmm2
    
    movq %r9, %rax
    addq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    addq %r10, %rax
    imulq $8, %rax
    movsd (%r13, %rax), %xmm3
    
    movq %r9, %rax
    addq $2, %rax
    addq $4, %rax
    imulq $56, %rax
    addq %r10, %rax
    imulq $8, %rax
    movsd (%r13, %rax), %xmm5
    
    # Smoothness indicators
    movsd %xmm0, %xmm6
    addsd %xmm2, %xmm6
    movsd .L_2(%rip), %xmm7
    mulsd %xmm1, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm6, %xmm7
    mulsd %xmm7, %xmm7
    
    movsd %xmm0, %xmm8
    movsd .L_4(%rip), %xmm9
    mulsd %xmm1, %xmm9
    subsd %xmm9, %xmm8
    movsd .L_3(%rip), %xmm9
    mulsd %xmm2, %xmm9
    addsd %xmm9, %xmm8
    mulsd %xmm8, %xmm8
    movsd .L_13o12(%rip), %xmm9
    mulsd %xmm7, %xmm9
    movsd .L_0p25(%rip), %xmm11
    mulsd %xmm8, %xmm11
    addsd %xmm11, %xmm9       # b1
    movsd %xmm9, -360(%rbp)
    
    movsd %xmm1, %xmm6
    addsd %xmm3, %xmm6
    movsd .L_2(%rip), %xmm7
    mulsd %xmm2, %xmm7
    subsd %xmm7, %xmm6
    mulsd %xmm6, %xmm6
    
    movsd %xmm1, %xmm7
    subsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7
    movsd .L_13o12(%rip), %xmm8
    mulsd %xmm6, %xmm8
    movsd .L_0p25(%rip), %xmm11
    mulsd %xmm7, %xmm11
    addsd %xmm11, %xmm8       # b2
    movsd %xmm8, -352(%rbp)
    
    movsd %xmm2, %xmm6
    addsd %xmm5, %xmm6
    movsd .L_2(%rip), %xmm7
    mulsd %xmm3, %xmm7
    subsd %xmm7, %xmm6
    mulsd %xmm6, %xmm6
    
    movsd .L_3(%rip), %xmm7
    mulsd %xmm2, %xmm7
    movsd .L_4(%rip), %xmm11
    mulsd %xmm3, %xmm11
    subsd %xmm11, %xmm7
    addsd %xmm5, %xmm7
    mulsd %xmm7, %xmm7
    movsd .L_13o12(%rip), %xmm8
    mulsd %xmm6, %xmm8
    movsd .L_0p25(%rip), %xmm11
    mulsd %xmm7, %xmm11
    addsd %xmm11, %xmm8       # b3
    movsd %xmm8, -344(%rbp)
    
    # tau = |b1 - b3|
    movsd -360(%rbp), %xmm6
    subsd -344(%rbp), %xmm6
    xorpd .L_sign(%rip), %xmm6
    
    # Weights a1, a2, a3 with tau adjustment
    movsd -360(%rbp), %xmm7
    movsd .L_eps36(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm6, %xmm9
    divsd %xmm7, %xmm9
    movsd .L_one(%rip), %xmm10
    addsd %xmm9, %xmm10
    movsd .L_0p1(%rip), %xmm11
    mulsd %xmm10, %xmm11       # a1
    
    movsd -352(%rbp), %xmm7
    addsd %xmm8, %xmm7
    movsd %xmm6, %xmm9
    divsd %xmm7, %xmm9
    addsd .L_one(%rip), %xmm9
    movsd .L_0p6(%rip), %xmm10
    mulsd %xmm9, %xmm10        # a2
    
    movsd -344(%rbp), %xmm7
    addsd %xmm8, %xmm7
    movsd %xmm6, %xmm9
    divsd %xmm7, %xmm9
    addsd .L_one(%rip), %xmm9
    movsd .L_0p3(%rip), %xmm12
    mulsd %xmm9, %xmm12        # a3
    
    movsd %xmm11, %xmm7
    addsd %xmm10, %xmm7
    addsd %xmm12, %xmm7
    movsd .L_one(%rip), %xmm8
    divsd %xmm7, %xmm8         # inv
    
    # up interpolation
    movsd .L_2o6(%rip), %xmm7
    mulsd %xmm0, %xmm7
    movsd .L_neg7o6(%rip), %xmm9
    mulsd %xmm1, %xmm9
    addsd %xmm9, %xmm7
    movsd .L_11o6(%rip), %xmm9
    mulsd %xmm2, %xmm9
    addsd %xmm9, %xmm7
    mulsd %xmm11, %xmm7
    mulsd %xmm8, %xmm7
    
    movsd .L_neg1o6(%rip), %xmm9
    mulsd %xmm1, %xmm9
    movsd .L_5o6(%rip), %xmm13
    mulsd %xmm2, %xmm13
    addsd %xmm13, %xmm9
    movsd .L_2o6(%rip), %xmm13
    mulsd %xmm3, %xmm13
    addsd %xmm13, %xmm9
    mulsd %xmm10, %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm7
    
    movsd .L_2o6(%rip), %xmm9
    mulsd %xmm2, %xmm9
    movsd .L_5o6(%rip), %xmm13
    mulsd %xmm3, %xmm13
    addsd %xmm13, %xmm9
    movsd .L_neg1o6(%rip), %xmm13
    mulsd %xmm5, %xmm13
    addsd %xmm13, %xmm9
    mulsd %xmm12, %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm7
    
    movsd .L_one(%rip), %xmm9
    subsd %xmm4, %xmm9
    movsd %xmm2, %xmm13
    mulsd %xmm9, %xmm13
    mulsd %xmm4, %xmm7
    addsd %xmm13, %xmm7        # up
    movsd %xmm7, -232(%rbp, %r10, 8)
    
    # um interpolation
    movsd .L_neg1o6(%rip), %xmm7
    mulsd %xmm0, %xmm7
    movsd .L_5o6(%rip), %xmm9
    mulsd %xmm1, %xmm9
    addsd %xmm9, %xmm7
    movsd .L_2o6(%rip), %xmm9
    mulsd %xmm2, %xmm9
    addsd %xmm9, %xmm7
    mulsd %xmm11, %xmm7
    mulsd %xmm8, %xmm7
    
    movsd .L_2o6(%rip), %xmm9
    mulsd %xmm1, %xmm9
    movsd .L_5o6(%rip), %xmm13
    mulsd %xmm2, %xmm13
    addsd %xmm13, %xmm9
    movsd .L_neg1o6(%rip), %xmm13
    mulsd %xmm3, %xmm13
    addsd %xmm13, %xmm9
    mulsd %xmm10, %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm7
    
    movsd .L_11o6(%rip), %xmm9
    mulsd %xmm2, %xmm9
    movsd .L_neg7o6(%rip), %xmm13
    mulsd %xmm3, %xmm13
    addsd %xmm13, %xmm9
    movsd .L_2o6(%rip), %xmm13
    mulsd %xmm5, %xmm13
    addsd %xmm13, %xmm9
    mulsd %xmm12, %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm7
    
    movsd .L_one(%rip), %xmm9
    subsd %xmm4, %xmm9
    movsd %xmm2, %xmm13
    mulsd %xmm9, %xmm13
    mulsd %xmm4, %xmm7
    addsd %xmm13, %xmm7        # um
    movsd %xmm7, -160(%rbp, %r10, 8)
    
    # Monotonicity check
    movsd -232(%rbp, %r10, 8), %xmm6
    movsd %xmm2, %xmm9
    subsd %xmm9, %xmm6
    movsd %xmm2, %xmm9
    movsd -160(%rbp, %r10, 8), %xmm13
    subsd %xmm13, %xmm9
    mulsd %xmm9, %xmm6
    
    xorpd %xmm7, %xmm7
    ucomisd %xmm7, %xmm6
    jbe .L_mono_fail
    jmp .L_recon_next
    
.L_mono_fail:
    movsd %xmm2, -232(%rbp, %r10, 8)
    movsd %xmm2, -160(%rbp, %r10, 8)
    
.L_recon_next:
    incq %r10
    jmp .L_recon_loop
    
.L_recon_end:
    
    # Apply floors
    movsd -232(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    minsd %xmm0, %xmm1
    movsd %xmm1, -232(%rbp)
    
    movsd -232(%rbp, 32), %xmm0
    movsd -24(%rbp), %xmm1
    minsd %xmm0, %xmm1
    movsd %xmm1, -232(%rbp, 32)
    
    movsd -160(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    minsd %xmm0, %xmm1
    movsd %xmm1, -160(%rbp)
    
    movsd -160(%rbp, 32), %xmm0
    movsd -24(%rbp), %xmm1
    minsd %xmm0, %xmm1
    movsd %xmm1, -160(%rbp, 32)
    
    # === RIEMANN & VISCOSITY ===
    cmpq $0, %r9
    jl .L_skip_riemann
    
    movsd -88(%rbp), %xmm0
    movsd -88(%rbp, 8), %xmm1
    movsd -88(%rbp, 32), %xmm2
    movsd -160(%rbp), %xmm3
    movsd -160(%rbp, 8), %xmm5
    movsd -160(%rbp, 32), %xmm6
    
    # Tiny check
    movsd -8(%rbp), %xmm7
    comisd %xmm7, %xmm0
    jbe .L_zero_flux_out
    comisd .L_zero(%rip), %xmm0
    jbe .L_zero_flux_out
    comisd %xmm7, %xmm3
    jbe .L_zero_flux_out
    comisd .L_zero(%rip), %xmm3
    jbe .L_zero_flux_out
    comisd %xmm7, %xmm2
    jbe .L_zero_flux_out
    comisd .L_zero(%rip), %xmm2
    jbe .L_zero_flux_out
    comisd %xmm7, %xmm6
    jbe .L_zero_flux_out
    comisd .L_zero(%rip), %xmm6
    jbe .L_zero_flux_out
    
    # Compute sound speeds
    movsd -88(%rbp, 40), %xmm7
    mulsd %xmm2, %xmm7
    divsd %xmm0, %xmm7
    sqrtsd %xmm7, %xmm7
    
    movsd -160(%rbp, 40), %xmm8
    mulsd %xmm6, %xmm8
    divsd %xmm3, %xmm8
    sqrtsd %xmm8, %xmm8
    
    # Wave speeds
    movsd %xmm1, %xmm9
    subsd %xmm7, %xmm9
    movsd %xmm5, %xmm10
    subsd %xmm8, %xmm10
    minsd %xmm10, %xmm9
    
    movsd %xmm1, %xmm10
    addsd %xmm7, %xmm10
    movsd %xmm5, %xmm11
    addsd %xmm8, %xmm11
    maxsd %xmm11, %xmm10
    
    # Build U, F arrays
    movsd %xmm0, -400(%rbp)
    movsd %xmm0, %xmm11
    movsd -88(%rbp, 8), %xmm12
    mulsd %xmm12, %xmm11
    movsd %xmm11, -392(%rbp)
    movsd %xmm0, %xmm11
    movsd -88(%rbp, 16), %xmm12
    mulsd %xmm12, %xmm11
    movsd %xmm11, -384(%rbp)
    movsd %xmm0, %xmm11
    movsd -88(%rbp, 24), %xmm12
    mulsd %xmm12, %xmm11
    movsd %xmm11, -376(%rbp)
    
    movsd .L_0p5(%rip), %xmm11
    movsd -88(%rbp, 8), %xmm12
    mulsd %xmm12, %xmm12
    movsd -88(%rbp, 16), %xmm13
    mulsd %xmm13, %xmm13
    addsd %xmm13, %xmm12
    movsd -88(%rbp, 24), %xmm13
    mulsd %xmm13, %xmm13
    addsd %xmm13, %xmm12
    mulsd %xmm12, %xmm11
    mulsd %xmm0, %xmm11
    movsd -88(%rbp, 48), %xmm12
    addsd %xmm12, %xmm11
    movsd %xmm11, -368(%rbp)
    
    movsd %xmm0, %xmm11
    mulsd %xmm1, %xmm11
    movsd %xmm11, -440(%rbp)
    movsd %xmm11, %xmm12
    mulsd %xmm1, %xmm12
    addsd %xmm2, %xmm12
    movsd %xmm12, -432(%rbp)
    movsd %xmm11, %xmm12
    movsd -88(%rbp, 16), %xmm13
    mulsd %xmm13, %xmm12
    movsd %xmm12, -424(%rbp)
    movsd %xmm11, %xmm12
    movsd -88(%rbp, 24), %xmm13
    mulsd %xmm13, %xmm12
    movsd %xmm12, -416(%rbp)
    
    movsd -368(%rbp), %xmm11
    addsd %xmm2, %xmm11
    mulsd %xmm1, %xmm11
    movsd %xmm11, -408(%rbp)
    
    # Similar for right state
    movsd %xmm3, -400(%rbp, 64)
    movsd %xmm3, %xmm11
    movsd -160(%rbp, 8), %xmm12
    mulsd %xmm12, %xmm11
    movsd %xmm11, -392(%rbp, 64)
    movsd %xmm3, %xmm11
    movsd -160(%rbp, 16), %xmm12
    mulsd %xmm12, %xmm11
    movsd %xmm11, -384(%rbp, 64)
    movsd %xmm3, %xmm11
    movsd -160(%rbp, 24), %xmm12
    mulsd %xmm12, %xmm11
    movsd %xmm11, -376(%rbp, 64)
    
    movsd .L_0p5(%rip), %xmm11
    movsd -160(%rbp, 8), %xmm12
    mulsd %xmm12, %xmm12
    movsd -160(%rbp, 16), %xmm13
    mulsd %xmm13, %xmm13
    addsd %xmm13, %xmm12
    movsd -160(%rbp, 24), %xmm13
    mulsd %xmm13, %xmm13
    addsd %xmm13, %xmm12
    mulsd %xmm12, %xmm11
    mulsd %xmm3, %xmm11
    movsd -160(%rbp, 48), %xmm12
    addsd %xmm12, %xmm11
    movsd %xmm11, -368(%rbp, 64)
    
    movsd %xmm3, %xmm11
    mulsd %xmm5, %xmm11
    movsd %xmm11, -440(%rbp, 64)
    movsd %xmm11, %xmm12
    mulsd %xmm5, %xmm12
    addsd %xmm6, %xmm12
    movsd %xmm12, -432(%rbp, 64)
    movsd %xmm11, %xmm12
    movsd -160(%rbp, 16), %xmm13
    mulsd %xmm13, %xmm12
    movsd %xmm12, -424(%rbp, 64)
    movsd %xmm11, %xmm12
    movsd -160(%rbp, 24), %xmm13
    mulsd %xmm13, %xmm12
    movsd %xmm12, -416(%rbp, 64)
    
    movsd -368(%rbp, 64), %xmm11
    addsd %xmm6, %xmm11
    mulsd %xmm5, %xmm11
    movsd %xmm11, -408(%rbp, 64)
    
    # Compute flux
    movq %r9, %rax
    imulq $40, %rax
    addq %rbx, %rax
    
    xorpd %xmm11, %xmm11
    ucomisd %xmm11, %xmm9
    jl .L_check_sr
    
    movq $5, %rcx
.L_copy_fl:
    movsd -440(%rbp, %rcx, 8), %xmm11
    movsd %xmm11, (%rax, %rcx, 8)
    loop .L_copy_fl
    jmp .L_visc_add
    
.L_check_sr:
    ucomisd %xmm11, %xmm10
    jg .L_hll_calc
    
    movq $5, %rcx
.L_copy_fr:
    movsd -440(%rbp, 64, %rcx), %xmm11
    movsd %xmm11, (%rax, %rcx, 8)
    loop .L_copy_fr
    jmp .L_visc_add
    
.L_hll_calc:
    movsd %xmm10, %xmm11
    subsd %xmm9, %xmm11
    
    movq $5, %rcx
.L_hll_loop:
    movsd -440(%rbp, %rcx, 8), %xmm12
    mulsd %xmm10, %xmm12
    movsd -440(%rbp, 64, %rcx), %xmm13
    mulsd %xmm9, %xmm13
    subsd %xmm13, %xmm12
    
    movsd -400(%rbp, 64, %rcx), %xmm13
    movsd -400(%rbp, %rcx, 8), %xmm14
    subsd %xmm14, %xmm13
    movsd %xmm10, %xmm14
    mulsd %xmm9, %xmm14
    mulsd %xmm13, %xmm14
    
    addsd %xmm14, %xmm12
    divsd %xmm11, %xmm12
    movsd %xmm12, (%rax, %rcx, 8)
    loop .L_hll_loop
    
.L_visc_add:
    movsd -160(%rbp, 8), %xmm0
    movsd -88(%rbp, 8), %xmm1
    subsd %xmm0, %xmm1
    xorpd .L_sign(%rip), %xmm1
    
    xorpd %xmm0, %xmm0
    maxsd %xmm0, %xmm1
    movsd -32(%rbp), %xmm0
    mulsd %xmm1, %xmm0
    
    movsd -88(%rbp), %xmm1
    movsd -160(%rbp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd (%rax), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rax)
    
    movsd -88(%rbp), %xmm1
    movsd -88(%rbp, 8), %xmm2
    mulsd %xmm2, %xmm1
    movsd -160(%rbp), %xmm2
    movsd -160(%rbp, 8), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd 8(%rax), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 8(%rax)
    
    movsd -88(%rbp), %xmm1
    movsd -88(%rbp, 16), %xmm2
    mulsd %xmm2, %xmm1
    movsd -160(%rbp), %xmm2
    movsd -160(%rbp, 16), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd 16(%rax), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 16(%rax)
    
    movsd -88(%rbp), %xmm1
    movsd -88(%rbp, 24), %xmm2
    mulsd %xmm2, %xmm1
    movsd -160(%rbp), %xmm2
    movsd -160(%rbp, 24), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd 24(%rax), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 24(%rax)
    
    movsd .L_0p5(%rip), %xmm1
    movsd -88(%rbp, 8), %xmm2
    mulsd %xmm2, %xmm2
    movsd -88(%rbp, 16), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd -88(%rbp, 24), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    movsd -88(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    movsd -88(%rbp, 48), %xmm1
    addsd %xmm1, %xmm2
    
    movsd .L_0p5(%rip), %xmm1
    movsd -160(%rbp, 8), %xmm3
    mulsd %xmm3, %xmm3
    movsd -160(%rbp, 16), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    movsd -160(%rbp, 24), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    mulsd %xmm3, %xmm1
    movsd -160(%rbp), %xmm3
    mulsd %xmm1, %xmm3
    movsd -160(%rbp, 48), %xmm1
    addsd %xmm1, %xmm3
    
    subsd %xmm3, %xmm2
    mulsd %xmm0, %xmm2
    movsd 32(%rax), %xmm1
    addsd %xmm2, %xmm1
    movsd %xmm1, 32(%rax)
    jmp .L_skip_riemann
    
.L_zero_flux_out:
    movq %r9, %rax
    imulq $40, %rax
    addq %rbx, %rax
    pxor %xmm0, %xmm0
    movq $5, %rcx
.L_zero_out:
    movsd %xmm0, (%rax)
    addq $8, %rax
    loop .L_zero_out
    
.L_skip_riemann:
    
    # Copy qp to prevp
    movq $7, %rcx
.L_copy_qp:
    movsd -232(%rbp, %rcx, 8), %xmm0
    movsd %xmm0, -88(%rbp, %rcx, 8)
    loop .L_copy_qp
    
    incq %r9
    jmp .L_main_loop
    
.L_main_loop_end:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    addq $512, %rsp
    popq %rbp
    retq

.section .rodata
.align 8
.L_zero:     .double 0.0
.L_one:      .double 1.0
.L_0p1:      .double 0.1
.L_0p25:     .double 0.25
.L_0p3:      .double 0.3
.L_0p5:      .double 0.5
.L_0p6:      .double 0.6
.L_0p75:     .double 0.75
.L_0p85:     .double 0.85
.L_2:        .double 2.0
.L_3:        .double 3.0
.L_4:        .double 4.0
.L_2o6:      .double 0.33333333333
.L_5o6:      .double 0.83333333333
.L_11o6:     .double 1.83333333333
.L_neg1o6:   .double -0.16666666667
.L_neg7o6:   .double -1.16666666667
.L_13o12:    .double 1.08333333333
.L_eps99:    .double 1e-99
.L_eps36:    .double 1e-36
.L_sign:     .quad 0x8000000000000000
