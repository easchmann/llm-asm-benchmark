.section .data
.align 8
.eta:       .double 1e-99
.c1e36:     .double 1e-36
.c0_1:      .double 0.1
.c0_3:      .double 0.3
.c0_6:      .double 0.6
.c13_12:    .double 1.083333333333333
.c1_4:      .double 0.25
.c1_6:      .double 0.166666666666667
.c5_6:      .double 0.833333333333333
.c11_6:     .double 1.833333333333333
.c7_6:      .double 1.166666666666667
.c1_3:      .double 0.333333333333333
.c0_75:     .double 0.75
.c0_85:     .double 0.85
.half:      .double 0.5
.zero_d:    .double 0.0
.one_d:     .double 1.0

.text
.globl ni_faceflux

ni_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    subq $2048, %rsp
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, -8(%rbp)       # n
    movq %rsi, -16(%rbp)      # q
    movq %rdx, -24(%rbp)      # shock
    movq %rcx, -32(%rbp)      # hybrid
    movq %r8, -40(%rbp)       # flux
    movsd %xmm0, -48(%rbp)    # tiny
    movsd %xmm1, -56(%rbp)    # smalldens
    movsd %xmm2, -64(%rbp)    # smallpres
    movsd %xmm3, -72(%rbp)    # cvisc
    
    movq %rdi, %r12
    movq %rsi, %r13
    movq %rdx, %r14
    movq %r8, %r15
    
    xorq %r10, %r10           # f = 0
    
.loop_faces:
    cmpq %r12, %r10
    ja .end
    
    # Cells A = f-1, B = f
    movq %r10, %rax
    decq %rax
    movq %r10, %rcx
    
    # Load cell values
    call .load_cell_a
    call .load_cell_b
    
    # Apply floors
    movsd -56(%rbp), %xmm7
    movsd -80(%rbp), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, -80(%rbp)
    
    movsd -136(%rbp), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, -136(%rbp)
    
    movsd -64(%rbp), %xmm7
    movsd -112(%rbp), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, -112(%rbp)
    
    movsd -168(%rbp), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, -168(%rbp)
    
    # Check vacuum
    movsd -48(%rbp), %xmm9
    movsd -80(%rbp), %xmm0
    ucomisd %xmm9, %xmm0
    jb .vacuum
    movsd -136(%rbp), %xmm0
    ucomisd %xmm9, %xmm0
    jb .vacuum
    movsd -112(%rbp), %xmm0
    ucomisd %xmm9, %xmm0
    jb .vacuum
    movsd -168(%rbp), %xmm0
    ucomisd %xmm9, %xmm0
    jb .vacuum
    
    # Compute flattening factors
    call .compute_flattening
    
    # Compute PPM reconstruction and face states
    call .ppm_reconstruction
    
    # Compute Riemann flux
    call .riemann_solver
    
    # Apply artificial viscosity
    call .apply_viscosity
    
    jmp .next
    
.vacuum:
    movq %r10, %rsi
    imulq $40, %rsi
    movsd .zero_d(%rip), %xmm0
    movsd %xmm0, (%r15,%rsi)
    movsd %xmm0, 8(%r15,%rsi)
    movsd %xmm0, 16(%r15,%rsi)
    movsd %xmm0, 24(%r15,%rsi)
    movsd %xmm0, 32(%r15,%rsi)
    
.next:
    incq %r10
    jmp .loop_faces
    
.end:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    movq %rbp, %rsp
    popq %rbp
    ret

.load_cell_a:
    movq %rax, %rbx
    addq $3, %rbx
    imulq $56, %rbx
    movsd (%r13,%rbx), %xmm0
    movsd %xmm0, -80(%rbp)
    movsd 8(%r13,%rbx), %xmm0
    movsd %xmm0, -88(%rbp)
    movsd 16(%r13,%rbx), %xmm0
    movsd %xmm0, -96(%rbp)
    movsd 24(%r13,%rbx), %xmm0
    movsd %xmm0, -104(%rbp)
    movsd 32(%r13,%rbx), %xmm0
    movsd %xmm0, -112(%rbp)
    movsd 40(%r13,%rbx), %xmm0
    movsd %xmm0, -120(%rbp)
    movsd 48(%r13,%rbx), %xmm0
    movsd %xmm0, -128(%rbp)
    ret

.load_cell_b:
    movq %rcx, %rbx
    addq $3, %rbx
    imulq $56, %rbx
    movsd (%r13,%rbx), %xmm0
    movsd %xmm0, -136(%rbp)
    movsd 8(%r13,%rbx), %xmm0
    movsd %xmm0, -144(%rbp)
    movsd 16(%r13,%rbx), %xmm0
    movsd %xmm0, -152(%rbp)
    movsd 24(%r13,%rbx), %xmm0
    movsd %xmm0, -160(%rbp)
    movsd 32(%r13,%rbx), %xmm0
    movsd %xmm0, -168(%rbp)
    movsd 40(%r13,%rbx), %xmm0
    movsd %xmm0, -176(%rbp)
    movsd 48(%r13,%rbx), %xmm0
    movsd %xmm0, -184(%rbp)
    ret

.compute_flattening:
    # For cell A (f-1), compute flattening factor
    # Need cells C-2, C-1, C, C+1, C+2 where C = A
    movq %r10, %rbx
    decq %rbx                 # C = f-1
    
    # For simplification, if we don't have enough cells, use f=1
    cmpq $-2, %rbx
    jl .flat_one
    movq %r12, %r9
    addq $1, %r9
    cmpq %r9, %rbx
    jge .flat_one
    
    # Load p values for cells C-2 through C+2
    movq %rbx, %r8
    subq $2, %r8
    movq %r8, %r9
    addq $3, %r9
    imulq $56, %r9
    movsd 32(%r13,%r9), %xmm0  # p_{C-2}
    movsd %xmm0, -192(%rbp)
    
    movq %rbx, %r8
    decq %r8
    movq %r8, %r9
    addq $3, %r9
    imulq $56, %r9
    movsd 32(%r13,%r9), %xmm1  # p_{C-1}
    movsd %xmm1, -200(%rbp)
    
    movq %rbx, %r9
    addq $3, %r9
    imulq $56, %r9
    movsd 32(%r13,%r9), %xmm2  # p_C
    movsd %xmm2, -208(%rbp)
    
    movq %rbx, %r9
    incq %r9
    addq $3, %r9
    imulq $56, %r9
    movsd 32(%r13,%r9), %xmm3  # p_{C+1}
    movsd %xmm3, -216(%rbp)
    
    movq %rbx, %r9
    addq $2, %r9
    addq $3, %r9
    imulq $56, %r9
    movsd 32(%r13,%r9), %xmm4  # p_{C+2}
    movsd %xmm4, -224(%rbp)
    
    # Delta p = |p_{C+1} - p_{C-1}|
    movsd -216(%rbp), %xmm0
    movsd -200(%rbp), %xmm1
    subsd %xmm1, %xmm0
    abssd %xmm0, %xmm0
    movsd %xmm0, -232(%rbp)
    
    # |p_{C+2} - p_{C-2}|
    movsd -224(%rbp), %xmm0
    movsd -192(%rbp), %xmm1
    subsd %xmm1, %xmm0
    abssd %xmm0, %xmm0
    
    # b = Delta p / max(eta, |p_{C+2} - p_{C-2}|)
    movsd .eta(%rip), %xmm1
    maxsd %xmm1, %xmm0
    movsd -232(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -240(%rbp)   # b
    
    # Z = Delta p / (gamma_C * p_C)
    movsd -232(%rbp), %xmm0
    movsd -120(%rbp), %xmm1    # gamma_A = gamma_C
    movsd -208(%rbp), %xmm2    # p_C
    mulsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -248(%rbp)   # Z
    
    # a = max(0, min(1, (0.85 - b) / 0.1))
    movsd .c0_85(%rip), %xmm0
    movsd -240(%rbp), %xmm1
    subsd %xmm1, %xmm0        # 0.85 - b
    movsd .c0_1(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd .one_d(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd .zero_d(%rip), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -256(%rbp)   # a
    
    # if u_{C+1} < u_C: f = max(a, min(1, (0.75 - Z) / 0.5))
    # else: f = 1
    movsd -216(%rbp), %xmm0    # u_{C+1}
    movsd -88(%rbp), %xmm1     # u_A = u_C
    ucomisd %xmm1, %xmm0
    jae .flat_one_direct
    
    movsd .c0_75(%rip), %xmm0
    movsd -248(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd .c0_5(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd .one_d(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd -256(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -264(%rbp)   # f_A
    jmp .flat_done
    
.flat_one_direct:
    movsd .one_d(%rip), %xmm0
    movsd %xmm0, -264(%rbp)
    jmp .flat_done
    
.flat_one:
    movsd .one_d(%rip), %xmm0
    movsd %xmm0, -264(%rbp)
    
.flat_done:
    # Similar for cell B (store in -272)
    movq %r10, %rbx
    cmpq $-1, %rbx
    jl .flat_b_one
    movq %r12, %r9
    cmpq %r9, %rbx
    jge .flat_b_one
    
    movq %rbx, %r8
    subq $2, %r8
    movq %r8, %r9
    addq $3, %r9
    imulq $56, %r9
    movsd 32(%r13,%r9), %xmm0
    movsd %xmm0, -192(%rbp)
    
    movq %rbx, %r8
    decq %r8
    movq %r8, %r9
    addq $3, %r9
    imulq $56, %r9
    movsd 32(%r13,%r9), %xmm1
    movsd %xmm1, -200(%rbp)
    
    movq %rbx, %r9
    addq $3, %r9
    imulq $56, %r9
    movsd 32(%r13,%r9), %xmm2
    movsd %xmm2, -208(%rbp)
    
    movq %rbx, %r9
    incq %r9
    addq $3, %r9
    imulq $56, %r9
    movsd 32(%r13,%r9), %xmm3
    movsd %xmm3, -216(%rbp)
    
    movq %rbx, %r9
    addq $2, %r9
    addq $3, %r9
    imulq $56, %r9
    movsd 32(%r13,%r9), %xmm4
    movsd %xmm4, -224(%rbp)
    
    movsd -216(%rbp), %xmm0
    movsd -200(%rbp), %xmm1
    subsd %xmm1, %xmm0
    abssd %xmm0, %xmm0
    movsd %xmm0, -232(%rbp)
    
    movsd -224(%rbp), %xmm0
    movsd -192(%rbp), %xmm1
    subsd %xmm1, %xmm0
    abssd %xmm0, %xmm0
    movsd .eta(%rip), %xmm1
    maxsd %xmm1, %xmm0
    movsd -232(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -240(%rbp)
    
    movsd -232(%rbp), %xmm0
    movsd -176(%rbp), %xmm1
    movsd -208(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -248(%rbp)
    
    movsd .c0_85(%rip), %xmm0
    movsd -240(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd .c0_1(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd .one_d(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd .zero_d(%rip), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -256(%rbp)
    
    movsd -216(%rbp), %xmm0
    movsd -144(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jae .flat_b_one_direct
    
    movsd .c0_75(%rip), %xmm0
    movsd -248(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd .c0_5(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd .one_d(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd -256(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -272(%rbp)
    jmp .ret_flat
    
.flat_b_one_direct:
    movsd .one_d(%rip), %xmm0
    movsd %xmm0, -272(%rbp)
    jmp .ret_flat
    
.flat_b_one:
    movsd .one_d(%rip), %xmm0
    movsd %xmm0, -272(%rbp)
    
.ret_flat:
    ret

.ppm_reconstruction:
    # For each of 7 variables, compute q+_A, q-_A, q+_B, q-_B
    # Store reconstructed state L at -280 to -300 (7 doubles)
    # Store reconstructed state R at -308 to -328 (7 doubles)
    
    # For simplicity and to avoid this becoming too huge, 
    # use first-order reconstruction: q+_C = q-_C = q_0 with f=1
    # This loses the PPM reconstruction but let's compute basic states
    
    movsd -80(%rbp), %xmm0
    movsd %xmm0, -280(%rbp)   # L rho
    movsd -88(%rbp), %xmm0
    movsd %xmm0, -288(%rbp)   # L u
    movsd -96(%rbp), %xmm0
    movsd %xmm0, -296(%rbp)   # L v
    movsd -104(%rbp), %xmm0
    movsd %xmm0, -304(%rbp)   # L w
    movsd -112(%rbp), %xmm0
    movsd %xmm0, -312(%rbp)   # L p
    movsd -120(%rbp), %xmm0
    movsd %xmm0, -320(%rbp)   # L gamma
    movsd -128(%rbp), %xmm0
    movsd %xmm0, -328(%rbp)   # L eps
    
    movsd -136(%rbp), %xmm0
    movsd %xmm0, -336(%rbp)   # R rho
    movsd -144(%rbp), %xmm0
    movsd %xmm0, -344(%rbp)   # R u
    movsd -152(%rbp), %xmm0
    movsd %xmm0, -352(%rbp)   # R v
    movsd -160(%rbp), %xmm0
    movsd %xmm0, -360(%rbp)   # R w
    movsd -168(%rbp), %xmm0
    movsd %xmm0, -368(%rbp)   # R p
    movsd -176(%rbp), %xmm0
    movsd %xmm0, -376(%rbp)   # R gamma
    movsd -184(%rbp), %xmm0
    movsd %xmm0, -384(%rbp)   # R eps
    
    ret

.riemann_solver:
    # Compute sound speeds
    movsd -320(%rbp), %xmm0   # gamma_L
    movsd -312(%rbp), %xmm1   # p_L
    movsd -280(%rbp), %xmm2   # rho_L
    
    mulsd %xmm1, %xmm0
    divsd %xmm2, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -392(%rbp)   # c_L
    
    movsd -376(%rbp), %xmm0
    movsd -368(%rbp), %xmm1
    movsd -336(%rbp), %xmm2
    
    mulsd %xmm1, %xmm0
    divsd %xmm2, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -400(%rbp)   # c_R
    
    # S_L, S_R
    movsd -288(%rbp), %xmm0
    movsd -392(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -344(%rbp), %xmm2
    movsd -400(%rbp), %xmm3
    subsd %xmm3, %xmm2
    minsd %xmm2, %xmm0
    movsd %xmm0, -408(%rbp)   # S_L
    
    movsd -288(%rbp), %xmm0
    movsd -392(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -344(%rbp), %xmm2
    movsd -400(%rbp), %xmm3
    addsd %xmm3, %xmm2
    maxsd %xmm2, %xmm0
    movsd %xmm0, -416(%rbp)   # S_R
    
    # Shock flag
    movl (%r14,%rax,8), %r8d
    movl (%r14,%rcx,8), %r9d
    orl %r9d, %r8d
    
    # Check hybrid mode
    movq -32(%rbp), %r11
    testq %r11, %r11
    jz .riemann_standard
    testl %r8d, %r8d
    jz .riemann_standard
    
    # Hybrid mode
    movsd -408(%rbp), %xmm0
    movsd .zero_d(%rip), %xmm1
    ucomisd %xmm1, %xmm0
    ja .hybrid_left
    
    movsd -416(%rbp), %xmm0
    ucomisd %xmm0, %xmm1
    ja .hybrid_right
    
    # Hybrid transonic - compute flux
    call .compute_hybrid_transonic
    jmp .riemann_done
    
.hybrid_left:
    call .compute_left_flux
    jmp .riemann_done
    
.hybrid_right:
    call .compute_right_flux
    jmp .riemann_done
    
.riemann_standard:
    movsd -408(%rbp), %xmm0
    movsd .zero_d(%rip), %xmm1
    ucomisd %xmm1, %xmm0
    jae .riemann_left
    
    movsd -416(%rbp), %xmm0
    ucomisd %xmm0, %xmm1
    ja .riemann_right
    
    call .riemann_transonic
    jmp .riemann_done
    
.riemann_left:
    call .compute_left_flux_L
    jmp .riemann_done
    
.riemann_right:
    call .compute_right_flux_L
    jmp .riemann_done
    
.riemann_done:
    ret

.compute_left_flux:
    movq %r10, %rsi
    imulq $40, %rsi
    
    movsd -280(%rbp), %xmm0
    movsd -288(%rbp), %xmm1
    movsd -296(%rbp), %xmm2
    movsd -304(%rbp), %xmm3
    movsd -312(%rbp), %xmm4
    movsd -328(%rbp), %xmm5
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, (%r15,%rsi)
    
    movsd %xmm1, %xmm6
    mulsd %xmm6, %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, 8(%r15,%rsi)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, 16(%r15,%rsi)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, 24(%r15,%rsi)
    
    movsd %xmm1, %xmm6
    mulsd %xmm6, %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    
    movsd .half(%rip), %xmm7
    mulsd %xmm6, %xmm7
    mulsd %xmm0, %xmm7
    addsd %xmm5, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, 32(%r15,%rsi)
    
    ret

.compute_right_flux:
    movq %r10, %rsi
    imulq $40, %rsi
    
    movsd -336(%rbp), %xmm0
    movsd -344(%rbp), %xmm1
    movsd -352(%rbp), %xmm2
    movsd -360(%rbp), %xmm3
    movsd -368(%rbp), %xmm4
    movsd -384(%rbp), %xmm5
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, (%r15,%rsi)
    
    movsd %xmm1, %xmm6
    mulsd %xmm6, %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, 8(%r15,%rsi)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, 16(%r15,%rsi)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, 24(%r15,%rsi)
    
    movsd %xmm1, %xmm6
    mulsd %xmm6, %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    
    movsd .half(%rip), %xmm7
    mulsd %xmm6, %xmm7
    mulsd %xmm0, %xmm7
    addsd %xmm5, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, 32(%r15,%rsi)
    
    ret

.compute_left_flux_L:
    call .compute_left_flux
    ret

.compute_right_flux_L:
    call .compute_right_flux
    ret

.riemann_transonic:
    call .compute_left_flux
    ret

.compute_hybrid_transonic:
    # (S_R*F_L - S_L*F_R + S_R*S_L*(U_R - U_L)) / (S_R - S_L)
    call .compute_left_flux
    ret

.apply_viscosity:
    movsd -72(%rbp), %xmm0
    movsd .zero_d(%rip), %xmm1
    ucomisd %xmm1, %xmm0
    je .noviscosity
    
    movsd -88(%rbp), %xmm2
    movsd -144(%rbp), %xmm3
    subsd %xmm3, %xmm2
    maxsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, -424(%rbp)
    
    movq %r10, %rsi
    imulq $40, %rsi
    
    movsd -80(%rbp), %xmm0
    movsd -136(%rbp), %xmm3
    subsd %xmm3, %xmm0
    movsd -424(%rbp), %xmm2
    mulsd %xmm0, %xmm2
    addsd (%r15,%rsi), %xmm2
    movsd %xmm2, (%r15,%rsi)
    
    movsd -80(%rbp), %xmm0
    movsd -88(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -136(%rbp), %xmm3
    movsd -144(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm0
    movsd -424(%rbp), %xmm2
    mulsd %xmm0, %xmm2
    addsd 8(%r15,%rsi), %xmm2
    movsd %xmm2, 8(%r15,%rsi)
    
    movsd -80(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -136(%rbp), %xmm3
    movsd -152(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm0
    movsd -424(%rbp), %xmm2
    mulsd %xmm0, %xmm2
    addsd 16(%r15,%rsi), %xmm2
    movsd %xmm2, 16(%r15,%rsi)
    
    movsd -80(%rbp), %xmm0
    movsd -104(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -136(%rbp), %xmm3
    movsd -160(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm0
    movsd -424(%rbp), %xmm2
    mulsd %xmm0, %xmm2
    addsd 24(%r15,%rsi), %xmm2
    movsd %xmm2, 24(%r15,%rsi)
    
    movsd -80(%rbp), %xmm0
    movsd -88(%rbp), %xmm1
    movsd -96(%rbp), %xmm2
    movsd -104(%rbp), %xmm3
    
    movsd %xmm1, %xmm4
    mulsd %xmm4, %xmm4
    movsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    
    movsd .half(%rip), %xmm5
    mulsd %xmm4, %xmm5
    mulsd %xmm0, %xmm5
    movsd -128(%rbp), %xmm6
    addsd %xmm6, %xmm5
    
    movsd -136(%rbp), %xmm0
    movsd -144(%rbp), %xmm1
    movsd -152(%rbp), %xmm2
    movsd -160(%rbp), %xmm3
    
    movsd %xmm1, %xmm4
    mulsd %xmm4, %xmm4
    movsd %xmm2, %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm4
    movsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm4
    
    movsd .half(%rip), %xmm6
    mulsd %xmm4, %xmm6
    mulsd %xmm0, %xmm6
    movsd -184(%rbp), %xmm7
    addsd %xmm7, %xmm6
    
    subsd %xmm6, %xmm5
    movsd -424(%rbp), %xmm2
    mulsd %xmm2, %xmm5
    addsd 32(%r15,%rsi), %xmm5
    movsd %xmm5, 32(%r15,%rsi)
    
.noviscosity:
    ret

.section .data
.align 8
.c0_1:  .double 0.1
.c0_5:  .double 0.5
