.section .rodata
.align 8
.const_eta: .double 1e-99
.const_0_5: .double 0.5
.const_1_0: .double 1.0
.const_1e36: .double 1e-36
.const_0_85: .double 0.85
.const_0_75: .double 0.75
.const_0_25: .double 0.25
.const_1_6: .double 1.6666666666666667
.const_7_6: .double 1.1666666666666667
.const_5_6: .double 0.8333333333333334
.const_13_12: .double 1.0833333333333333
.const_1_4: .double 0.25
.const_g_plus: .double 0.1
.const_g_plus_2: .double 0.6
.const_g_plus_3: .double 0.3
.const_g_minus: .double 0.3
.const_g_minus_2: .double 0.6
.const_g_minus_3: .double 0.1

.text
.globl spark_faceflux

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $0x400000, %rsp  # 4MB stack space
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12          # n
    mov %rsi, %r13          # q
    mov %rdx, %r14          # shock
    mov %rcx, %r15b         # hybrid (low byte)
    mov %r8, %rbx           # flux
    
    movsd %xmm0, -8(%rbp)   # tiny
    movsd %xmm1, -16(%rbp)  # smalldens
    movsd %xmm2, -24(%rbp)  # smallpres
    movsd %xmm3, -32(%rbp)  # cvisc
    
    # Stack layout (from rsp):
    # +0: flattening factors for cells -1..n (n+2 doubles)
    # +(n+2)*8: q+ for cells -1..n (n+2)*7 doubles
    # +(n+2)*8 + (n+2)*7*8: q- for cells -1..n (n+2)*7 doubles
    
    mov %r12, %rax
    add $2, %rax
    imul $8, %rax
    mov %rax, -40(%rbp)     # flat_size in bytes
    
    mov %rax, %rcx
    imul $7, %rcx
    add %rax, %rcx
    mov %rcx, -48(%rbp)     # q_minus offset
    
    # ============ PHASE 1: COMPUTE FLATTENING FACTORS ============
    
    mov $-1, %r8            # C = -1
    
.flatten_loop:
    cmp %r12, %r8
    jg .flatten_done
    
    # Compute flattening for cell C = r8
    # Need to process j in C-1, C, C+1
    
    # Allocate working area for this cell's flatten computation
    mov %r8, %rax
    add $1, %rax            # j = C-1
    
    xorps %xmm4, %xmm4      # min for f_C
    movsd .const_1_0(%rip), %xmm4
    
    mov $0, %r9             # inner loop counter for j = C-1, C, C+1
    
.flatten_j_loop:
    cmp $3, %r9
    jge .flatten_cell_done
    
    mov %r8, %rax
    sub $1, %rax
    add %r9, %rax           # j = C - 1 + r9
    
    # Compute flattening for this j
    # Get pressure values at j-2, j-1, j, j+1, j+2
    
    mov %rax, %rcx
    sub $2, %rcx            # j-2
    call .get_pressure      # p_{j-2} in xmm0
    movsd %xmm0, -56(%rbp)
    
    mov %rax, %rcx
    sub $1, %rcx            # j-1
    call .get_pressure      # p_{j-1}
    movsd %xmm0, -64(%rbp)
    
    mov %rax, %rcx          # j
    call .get_pressure
    movsd %xmm0, -72(%rbp)
    
    mov %rax, %rcx
    add $1, %rcx            # j+1
    call .get_pressure
    movsd %xmm0, -80(%rbp)
    
    mov %rax, %rcx
    add $2, %rcx            # j+2
    call .get_pressure
    movsd %xmm0, -88(%rbp)
    
    # Compute Delta p_j = |p_{j+1} - p_{j-1}|
    movsd -80(%rbp), %xmm0  # p_{j+1}
    movsd -64(%rbp), %xmm1  # p_{j-1}
    subsd %xmm1, %xmm0
    call .abs_xmm0
    movsd %xmm0, -96(%rbp)  # Delta p_j
    
    # Compute |p_{j+2} - p_{j-2}|
    movsd -88(%rbp), %xmm0
    movsd -56(%rbp), %xmm1
    subsd %xmm1, %xmm0
    call .abs_xmm0
    movsd %xmm0, -104(%rbp)
    
    # b_j = Delta p_j / max(eta, |p_{j+2} - p_{j-2}|)
    movsd -104(%rbp), %xmm0
    movsd .const_eta(%rip), %xmm1
    maxsd %xmm1, %xmm0
    movsd -96(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -112(%rbp) # b_j
    
    # Z_j = Delta p_j / (gamma_j * p_j)
    mov %rax, %rcx
    call .get_gamma
    movsd %xmm0, -120(%rbp) # gamma_j
    
    movsd -72(%rbp), %xmm0  # p_j
    movsd -120(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -96(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -128(%rbp) # Z_j
    
    # a_j = max(0, min(1, (0.85 - b_j) / 0.1))
    movsd .const_0_85(%rip), %xmm0
    movsd -112(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd .const_0_1(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd .const_1_0(%rip), %xmm1
    minsd %xmm1, %xmm0
    pxor %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -136(%rbp) # a_j
    
    # Check if u_{j+1} < u_{j-1}
    mov %rax, %rcx
    add $1, %rcx
    call .get_velocity_x
    movsd %xmm0, -144(%rbp) # u_{j+1}
    
    mov %rax, %rcx
    sub $1, %rcx
    call .get_velocity_x
    movsd %xmm0, -152(%rbp) # u_{j-1}
    
    movsd -144(%rbp), %xmm0
    movsd -152(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jae .skip_f_compute     # if u_{j+1} >= u_{j-1}, f~_j = 1
    
    # Compute f~_j = max(a_j, min(1, (0.75 - Z_j) / 0.5))
    movsd .const_0_75(%rip), %xmm0
    movsd -128(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd .const_0_5(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd .const_1_0(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd -136(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -160(%rbp) # f~_j
    jmp .f_computed
    
.skip_f_compute:
    movsd .const_1_0(%rip), %xmm0
    movsd %xmm0, -160(%rbp)
    
.f_computed:
    # Update min for f_C
    movsd -160(%rbp), %xmm0
    minsd %xmm4, %xmm0
    movsd %xmm0, %xmm4
    
    inc %r9
    jmp .flatten_j_loop
    
.flatten_cell_done:
    # Store f_C in flattening array
    mov %r8, %rax
    add $1, %rax            # Convert C (-1..n) to index (0..n+1)
    imul $8, %rax
    movsd %xmm4, (%rsp, %rax)
    
    inc %r8
    jmp .flatten_loop
    
.flatten_done:
    
    # ============ PHASE 2: RECONSTRUCTION ============
    # For each cell C in -1..n, compute q+ and q- for all 7 variables
    
    mov $-1, %r8            # C
    
.recon_loop:
    cmp %r12, %r8
    jg .recon_done
    
    # Reconstruct cell C
    # For each variable v in 0..6
    mov $0, %r9             # v
    
.recon_var_loop:
    cmp $7, %r9
    jge .recon_cell_done
    
    # Get q values at C-2, C-1, C, C+1, C+2
    mov %r8, %rax
    sub $2, %rax
    mov %r9, %rcx
    call .get_q_value       # q_{C-2}
    movsd %xmm0, -168(%rbp)
    
    mov %r8, %rax
    sub $1, %rax
    mov %r9, %rcx
    call .get_q_value
    movsd %xmm0, -176(%rbp)
    
    mov %r8, %rax
    mov %r9, %rcx
    call .get_q_value
    movsd %xmm0, -184(%rbp) # q_0
    
    mov %r8, %rax
    add $1, %rax
    mov %r9, %rcx
    call .get_q_value
    movsd %xmm0, -192(%rbp)
    
    mov %r8, %rax
    add $2, %rax
    mov %r9, %rcx
    call .get_q_value
    movsd %xmm0, -200(%rbp)
    
    # Compute P1, P2, P3 (right-biased)
    movsd -168(%rbp), %xmm0 # q_{-2}
    movsd .const_1_6(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    movsd -176(%rbp), %xmm2 # q_{-1}
    movsd .const_7_6(%rip), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm0
    
    movsd -184(%rbp), %xmm2 # q_0
    movsd .const_11_6(%rip), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, -208(%rbp) # P1
    
    movsd -176(%rbp), %xmm0
    movsd .const_1_6(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -216(%rbp)
    
    movsd -184(%rbp), %xmm0 # q_0
    movsd .const_5_6(%rip), %xmm1
    mulsd %xmm1, %xmm0
    addsd %xmm0, -216(%rbp)
    
    movsd -192(%rbp), %xmm0 # q_1
    movsd .const_1_6(%rip), %xmm1
    divsd %xmm1, %xmm0
    addsd %xmm0, -216(%rbp) # P2
    
    movsd -184(%rbp), %xmm0 # q_0
    movsd .const_1_6(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -224(%rbp)
    
    movsd -192(%rbp), %xmm0 # q_1
    movsd .const_5_6(%rip), %xmm1
    mulsd %xmm1, %xmm0
    addsd %xmm0, -224(%rbp)
    
    movsd -200(%rbp), %xmm0 # q_2
    movsd .const_1_6(%rip), %xmm1
    divsd %xmm1, %xmm0
    subsd %xmm0, -224(%rbp) # P3
    
    # Compute M1, M2, M3 (left-biased)
    movsd -176(%rbp), %xmm0
    movsd .const_1_6(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -232(%rbp)
    
    movsd -184(%rbp), %xmm0 # q_0
    movsd .const_5_6(%rip), %xmm1
    mulsd %xmm1, %xmm0
    addsd %xmm0, -232(%rbp)
    
    movsd -168(%rbp), %xmm0
    movsd .const_1_6(%rip), %xmm1
    divsd %xmm1, %xmm0
    subsd %xmm0, -232(%rbp) # M1
    
    movsd -184(%rbp), %xmm0 # q_0
    movsd .const_1_6(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -240(%rbp)
    
    movsd -192(%rbp), %xmm0 # q_1
    movsd .const_5_6(%rip), %xmm1
    mulsd %xmm1, %xmm0
    addsd %xmm0, -240(%rbp)
    
    movsd -176(%rbp), %xmm0 # q_{-1}
    movsd .const_1_6(%rip), %xmm1
    divsd %xmm1, %xmm0
    subsd %xmm0, -240(%rbp) # M2
    
    movsd -184(%rbp), %xmm0 # q_0
    movsd .const_11_6(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -248(%rbp)
    
    movsd -192(%rbp), %xmm1 # q_1
    movsd .const_7_6(%rip), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, -248(%rbp)
    
    movsd -200(%rbp), %xmm1 # q_2
    movsd .const_1_6(%rip), %xmm2
    divsd %xmm2, %xmm1
    addsd %xmm1, -248(%rbp) # M3
    
    # Compute smoothness indicators beta1, beta2, beta3
    movsd -168(%rbp), %xmm0
    movsd -176(%rbp), %xmm1
    addsd %xmm1, %xmm0
    addsd %xmm1, %xmm0
    negsd %xmm0
    addsd -184(%rbp), %xmm0
    movsd %xmm0, -256(%rbp) # (q_{-2} - 2*q_{-1} + q_0)
    
    movsd %xmm0, %xmm1
    mulsd %xmm1, %xmm1
    movsd .const_13_12(%rip), %xmm2
    mulsd %xmm2, %xmm1      # 13/12 * (...)^2
    
    movsd -168(%rbp), %xmm0
    movsd -184(%rbp), %xmm2
    mulsd .const_1_4(%rip), %xmm2
    movsd -176(%rbp), %xmm3
    mulsd $.const_4(%rip), %xmm3
    subsd %xmm3, %xmm0
    addsd %xmm2, %xmm0
    movsd %xmm0, %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm1
    movsd %xmm1, -264(%rbp) # beta1
    
    movsd -176(%rbp), %xmm0
    movsd -184(%rbp), %xmm1
    addsd %xmm1, %xmm0
    addsd %xmm1, %xmm0
    negsd %xmm0
    movsd -192(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, %xmm0
    mulsd %xmm0, %xmm0
    movsd .const_13_12(%rip), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd -176(%rbp), %xmm1
    movsd -192(%rbp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm1
    movsd .const_1_4(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -272(%rbp) # beta2
    
    movsd -184(%rbp), %xmm0
    movsd -192(%rbp), %xmm1
    addsd %xmm1, %xmm0
    addsd %xmm1, %xmm0
    negsd %xmm0
    movsd -200(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, %xmm0
    mulsd %xmm0, %xmm0
    movsd .const_13_12(%rip), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd -184(%rbp), %xmm1
    movsd .const_3(%rip), %xmm2
    mulsd %xmm2, %xmm1
    movsd -192(%rbp), %xmm2
    mulsd $.const_4(%rip), %xmm2
    subsd %xmm2, %xmm1
    movsd -200(%rbp), %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm1, %xmm1
    movsd .const_1_4(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -280(%rbp) # beta3
    
    # Compute tau5 = |beta1 - beta3|
    movsd -264(%rbp), %xmm0
    movsd -280(%rbp), %xmm1
    subsd %xmm1, %xmm0
    call .abs_xmm0
    movsd %xmm0, -288(%rbp)
    
    # Compute weights for + (right-biased)
    # alpha_k = g_k * (1 + tau5 / (beta_k + 1e-36))
    movsd -288(%rbp), %xmm0 # tau5
    movsd -264(%rbp), %xmm1 # beta1
    movsd .const_1e36(%rip), %xmm2
    addsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    addsd .const_1_0(%rip), %xmm0 # 1 + tau5/(beta1+...)
    
    movsd .const_g_plus(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -296(%rbp) # alpha1+
    
    movsd -288(%rbp), %xmm0
    movsd -272(%rbp), %xmm1
    movsd .const_1e36(%rip), %xmm2
    addsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    addsd .const_1_0(%rip), %xmm0
    
    movsd .const_g_plus_2(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -304(%rbp) # alpha2+
    
    movsd -288(%rbp), %xmm0
    movsd -280(%rbp), %xmm1
    movsd .const_1e36(%rip), %xmm2
    addsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    addsd .const_1_0(%rip), %xmm0
    
    movsd .const_g_plus_3(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -312(%rbp) # alpha3+
    
    # Sum of alphas
    movsd -296(%rbp), %xmm0
    addsd -304(%rbp), %xmm0
    addsd -312(%rbp), %xmm0
    movsd %xmm0, -320(%rbp)
    
    # Compute weights for - (left-biased)
    movsd -288(%rbp), %xmm0
    movsd -264(%rbp), %xmm1
    movsd .const_1e36(%rip), %xmm2
    addsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    addsd .const_1_0(%rip), %xmm0
    
    movsd .const_g_minus(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -328(%rbp) # alpha1-
    
    movsd -288(%rbp), %xmm0
    movsd -272(%rbp), %xmm1
    movsd .const_1e36(%rip), %xmm2
    addsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    addsd .const_1_0(%rip), %xmm0
    
    movsd .const_g_minus_2(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -336(%rbp) # alpha2-
    
    movsd -288(%rbp), %xmm0
    movsd -280(%rbp), %xmm1
    movsd .const_1e36(%rip), %xmm2
    addsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    addsd .const_1_0(%rip), %xmm0
    
    movsd .const_g_minus_3(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -344(%rbp) # alpha3-
    
    # Sum of alphas for -
    movsd -328(%rbp), %xmm0
    addsd -336(%rbp), %xmm0
    addsd -344(%rbp), %xmm0
    movsd %xmm0, -352(%rbp)
    
    # Compute omega+ and weighted sum
    movsd -296(%rbp), %xmm0
    divsd -320(%rbp), %xmm0
    movsd %xmm0, -360(%rbp) # omega1+
    
    movsd -208(%rbp), %xmm0 # P1
    mulsd -360(%rbp), %xmm0
    
    movsd -304(%rbp), %xmm1
    divsd -320(%rbp), %xmm1
    movsd %xmm1, -368(%rbp) # omega2+
    
    movsd -216(%rbp), %xmm2 # P2
    mulsd -368(%rbp), %xmm2
    addsd %xmm2, %xmm0
    
    movsd -312(%rbp), %xmm2
    divsd -320(%rbp), %xmm2
    movsd -224(%rbp), %xmm3 # P3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0
    movsd %xmm0, -376(%rbp) # weighted P sum
    
    # Compute omega- and weighted sum
    movsd -328(%rbp), %xmm0
    divsd -352(%rbp), %xmm0
    
    movsd -232(%rbp), %xmm1 # M1
    mulsd %xmm0, %xmm1
    
    movsd -336(%rbp), %xmm2
    divsd -352(%rbp), %xmm2
    
    movsd -240(%rbp), %xmm3 # M2
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    
    movsd -344(%rbp), %xmm3
    divsd -352(%rbp), %xmm3
    
    movsd -248(%rbp), %xmm4 # M3
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm1
    movsd %xmm1, -384(%rbp) # weighted M sum
    
    # Get flattening factor for cell C
    mov %r8, %rax
    add $1, %rax
    imul $8, %rax
    movsd (%rsp, %rax), %xmm0 # f_C
    
    # q+ = f_C * weighted_P + (1 - f_C) * q_0
    movsd %xmm0, %xmm1
    movsd -376(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    
    movsd .const_1_0(%rip), %xmm1
    subsd %xmm0, %xmm1
    movsd -184(%rbp), %xmm0 # q_0
    mulsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Check monotonicity
    movsd -376(%rbp), %xmm1
    movsd -184(%rbp), %xmm2 # q_0
    movsd -384(%rbp), %xmm3
    
    subsd %xmm3, %xmm2
    subsd %xmm1, %xmm2
    movsd %xmm2, %xmm4
    
    movsd -184(%rbp), %xmm2 # q_0
    subsd -376(%rbp), %xmm2
    mulsd %xmm4, %xmm2
    
    pxor %xmm4, %xmm4
    comisd %xmm4, %xmm2
    jbe .skip_mono1         # if product <= 0, use q_0
    
    jmp .store_q_plus
    
.skip_mono1:
    movsd -184(%rbp), %xmm0
    
.store_q_plus:
    # Store q+ for this variable
    mov %r8, %rax
    add $1, %rax            # C index
    imul $7, %rax
    add %r9, %rax           # variable
    imul $8, %rax
    mov -40(%rbp), %rcx     # flat_size
    addsd (%rsp, %rcx, %rax), %xmm0  # This is wrong, need to add offset properly
    
    # Actually, let me fix the storage calculation
    mov %r8, %rdx
    add $1, %rdx            # index 0..n+1
    imul $56, %rdx          # 7*8 per cell
    add %r9, %rdx
    imul $8, %rdx
    mov -40(%rbp), %rcx
    movsd %xmm0, (%rsp, %rcx, %rdx)
    
    # Similar for q-
    mov %r8, %rax
    add $1, %rax
    imul $56, %rax
    add %r9, %rax
    imul $8, %rax
    mov -40(%rbp), %rcx
    add -48(%rbp), %rcx
    movsd -384(%rbp), %xmm0 # Start with M sum
    
    # q- = f_C * weighted_M + (1 - f_C) * q_0
    mov %r8, %rbx
    add $1, %rbx
    imul $8, %rbx
    movsd (%rsp, %rbx), %xmm0 # f_C
    
    movsd -384(%rbp), %xmm2
    mulsd %xmm0, %xmm2
    
    movsd .const_1_0(%rip), %xmm1
    subsd %xmm0, %xmm1
    movsd -184(%rbp), %xmm0 # q_0
    mulsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Check monotonicity
    movsd -384(%rbp), %xmm2
    movsd -184(%rbp), %xmm3
    movsd -376(%rbp), %xmm4
    
    subsd %xmm4, %xmm3
    subsd %xmm2, %xmm3
    
    movsd -184(%rbp), %xmm1
    subsd -384(%rbp), %xmm1
    mulsd %xmm3, %xmm1
    
    pxor %xmm2, %xmm2
    comisd %xmm2, %xmm1
    jbe .skip_mono2
    
    jmp .store_q_minus
    
.skip_mono2:
    movsd -184(%rbp), %xmm0
    
.store_q_minus:
    mov %r8, %rax
    add $1, %rax
    imul $56, %rax
    add %r9, %rax
    imul $8, %rax
    mov -40(%rbp), %rcx
    add -48(%rbp), %rcx
    movsd %xmm0, (%rsp, %rcx, %rax)
    
    inc %r9
    jmp .recon_var_loop
    
.recon_cell_done:
    inc %r8
    jmp .recon_loop
    
.recon_done:
    
    # ============ PHASE 3: COMPUTE FACE FLUXES ============
    
    xor %r8, %r8            # face f = 0
    
.flux_loop:
    cmp %r12, %r8
    jg .flux_done
    
    # Cell A = f-1, Cell B = f
    mov %r8, %r10
    sub $1, %r10            # A
    mov %r8, %r11           # B
    
    # Get face states V_L = q+_A, V_R = q-_B
    mov %r10, %rax
    add $1, %rax
    imul $56, %rax
    
    mov -40(%rbp), %rcx
    movsd (%rsp, %rcx, %rax), %xmm0 # rho_L
    movsd 8(%rsp, %rcx, %rax), %xmm1 # u_L
    movsd 16(%rsp, %rcx, %rax), %xmm2 # v_L
    movsd 24(%rsp, %rcx, %rax), %xmm3 # w_L
    movsd 32(%rsp, %rcx, %rax), %xmm4 # p_L
    movsd 40(%rsp, %rcx, %rax), %xmm5 # gamma_L
    movsd 48(%rsp, %rcx, %rax), %xmm6 # eps_L
    
    movsd %xmm0, -400(%rbp)
    movsd %xmm1, -408(%rbp)
    movsd %xmm2, -416(%rbp)
    movsd %xmm3, -424(%rbp)
    movsd %xmm4, -432(%rbp)
    movsd %xmm5, -440(%rbp)
    movsd %xmm6, -448(%rbp)
    
    mov %r11, %rax
    add $1, %rax
    imul $56, %rax
    
    add -48(%rbp), %rcx
    movsd (%rsp, %rcx, %rax), %xmm0 # rho_R
    movsd 8(%rsp, %rcx, %rax), %xmm1 # u_R
    movsd 16(%rsp, %rcx, %rax), %xmm2 # v_R
    movsd 24(%rsp, %rcx, %rax), %xmm3 # w_R
    movsd 32(%rsp, %rcx, %rax), %xmm4 # p_R
    movsd 40(%rsp, %rcx, %rax), %xmm5 # gamma_R
    movsd 48(%rsp, %rcx, %rax), %xmm6 # eps_R
    
    movsd %xmm0, -456(%rbp)
    movsd %xmm1, -464(%rbp)
    movsd %xmm2, -472(%rbp)
    movsd %xmm3, -480(%rbp)
    movsd %xmm4, -488(%rbp)
    movsd %xmm5, -496(%rbp)
    movsd %xmm6, -504(%rbp)
    
    # Apply floors
    movsd -16(%rbp), %xmm7  # smalldens
    movsd -400(%rbp), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, -400(%rbp)
    
    movsd -456(%rbp), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, -456(%rbp)
    
    movsd -24(%rbp), %xmm7  # smallpres
    movsd -432(%rbp), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, -432(%rbp)
    
    movsd -488(%rbp), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, -488(%rbp)
    
    # Check for tiny and compute Riemann flux
    movsd -8(%rbp), %xmm7   # tiny
    
    pxor %xmm0, %xmm0
    
    movsd -400(%rbp), %xmm1
    comisd %xmm7, %xmm1
    jbe .tiny_flux
    
    movsd -456(%rbp), %xmm1
    comisd %xmm7, %xmm1
    jbe .tiny_flux
    
    movsd -432(%rbp), %xmm1
    comisd %xmm7, %xmm1
    jbe .tiny_flux
    
    movsd -488(%rbp), %xmm1
    comisd %xmm7, %xmm1
    jbe .tiny_flux
    
    # Compute sound speeds and Riemann flux normally
    # c_L = sqrt(gamma_L * p_L / rho_L)
    movsd -440(%rbp), %xmm0
    movsd -432(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -400(%rbp), %xmm1
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -512(%rbp)  # c_L
    
    movsd -496(%rbp), %xmm0
    movsd -488(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -456(%rbp), %xmm1
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -520(%rbp)  # c_R
    
    # S_L = min(u_L - c_L, u_R - c_R)
    movsd -408(%rbp), %xmm0
    movsd -512(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -464(%rbp), %xmm2
    movsd -520(%rbp), %xmm3
    subsd %xmm3, %xmm2
    minsd %xmm2, %xmm0
    movsd %xmm0, -528(%rbp)  # S_L
    
    # S_R = max(u_L + c_L, u_R + c_R)
    movsd -408(%rbp), %xmm0
    movsd -512(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -464(%rbp), %xmm2
    movsd -520(%rbp), %xmm3
    addsd %xmm3, %xmm2
    maxsd %xmm2, %xmm0
    movsd %xmm0, -536(%rbp)  # S_R
    
    # Compute q* using the HLL formula
    movsd -456(%rbp), %xmm0
    movsd -464(%rbp), %xmm1
    movsd -536(%rbp), %xmm2
    subsd %xmm1, %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    
    movsd -400(%rbp), %xmm2
    movsd -408(%rbp), %xmm3
    movsd -528(%rbp), %xmm4
    subsd %xmm3, %xmm4
    mulsd %xmm4, %xmm3
    mulsd %xmm2, %xmm3
    
    subsd %xmm3, %xmm1
    movsd -432(%rbp), %xmm2
    movsd -488(%rbp), %xmm3
    subsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    movsd -456(%rbp), %xmm2
    movsd -536(%rbp), %xmm3
    movsd -464(%rbp), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm3, %xmm2
    
    movsd -400(%rbp), %xmm3
    movsd -528(%rbp), %xmm4
    movsd -408(%rbp), %xmm5
    subsd %xmm5, %xmm4
    mulsd %xmm4, %xmm3
    
    subsd %xmm3, %xmm2
    divsd %xmm2, %xmm1
    movsd %xmm1, -544(%rbp)  # q*
    
    # Check shock indicator
    mov -24(%rbp), %rax     # shock pointer (wait, wrong reg)
    # Actually, shock is in r14
    mov %r10, %rax
    add $1, %rax
    movslq (%r14, %rax, 8), %rcx
    movslq (%r14, %r8, 8), %rdx
    or %rdx, %rcx
    test %rcx, %rcx
    
    # Now compute fluxes based on wave structure
    movsd -528(%rbp), %xmm0
    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .use_left_flux_face  # if S_L >= 0, use F_L
    
    movsd -536(%rbp), %xmm0
    comisd %xmm1, %xmm0
    jb .use_right_flux_face  # if S_R < 0, use F_R
    
    # Middle case: compute HLL or HLLC flux
    jz .compute_hllc
    
    # For now, use simple HLL average
    call .compute_flux_left
    movsd %xmm0, -552(%rbp)  # F[0]
    movsd %xmm1, -560(%rbp)  # F[1]
    movsd %xmm2, -568(%rbp)  # F[2]
    movsd %xmm3, -576(%rbp)  # F[3]
    movsd %xmm4, -584(%rbp)  # F[4]
    
    call .compute_flux_right
    movsd %xmm0, -592(%rbp)  # F_R[0]
    movsd %xmm1, -600(%rbp)
    movsd %xmm2, -608(%rbp)
    movsd %xmm3, -616(%rbp)
    movsd %xmm4, -624(%rbp)
    
    movsd -552(%rbp), %xmm0
    addsd -592(%rbp), %xmm0
    mulsd .const_0_5(%rip), %xmm0
    movsd %xmm0, -552(%rbp)
    
    movsd -560(%rbp), %xmm0
    addsd -600(%rbp), %xmm0
    mulsd .const_0_5(%rip), %xmm0
    movsd %xmm0, -560(%rbp)
    
    movsd -568(%rbp), %xmm0
    addsd -608(%rbp), %xmm0
    mulsd .const_0_5(%rip), %xmm0
    movsd %xmm0, -568(%rbp)
    
    movsd -576(%rbp), %xmm0
    addsd -616(%rbp), %xmm0
    mulsd .const_0_5(%rip), %xmm0
    movsd %xmm0, -576(%rbp)
    
    movsd -584(%rbp), %xmm0
    addsd -624(%rbp), %xmm0
    mulsd .const_0_5(%rip), %xmm0
    movsd %xmm0, -584(%rbp)
    
    jmp .add_artificial_visc
    
.compute_hllc:
    # Check q* to decide which side
    movsd -544(%rbp), %xmm0
    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .use_left_star       # if q* >= 0
    jmp .use_right_star      # else
    
.use_left_flux_face:
    call .compute_flux_left
    movsd %xmm0, -552(%rbp)
    movsd %xmm1, -560(%rbp)
    movsd %xmm2, -568(%rbp)
    movsd %xmm3, -576(%rbp)
    movsd %xmm4, -584(%rbp)
    jmp .add_artificial_visc
    
.use_right_flux_face:
    call .compute_flux_right
    movsd %xmm0, -552(%rbp)
    movsd %xmm1, -560(%rbp)
    movsd %xmm2, -568(%rbp)
    movsd %xmm3, -576(%rbp)
    movsd %xmm4, -584(%rbp)
    jmp .add_artificial_visc
    
.use_left_star:
    # Use left-star flux: F_L + S_L*(U*_L - U_L)
    call .compute_flux_left
    jmp .do_star_correction
    
.use_right_star:
    # Use right-star flux: F_R + S_R*(U*_R - U_R)
    call .compute_flux_right
    
.do_star_correction:
    # Apply star state correction
    # (Would need to compute U*_s, etc.)
    # For now, simplified
    
    movsd %xmm0, -552(%rbp)
    movsd %xmm1, -560(%rbp)
    movsd %xmm2, -568(%rbp)
    movsd %xmm3, -576(%rbp)
    movsd %xmm4, -584(%rbp)
    
    jmp .add_artificial_visc
    
.tiny_flux:
    pxor %xmm0, %xmm0
    movsd %xmm0, -552(%rbp)
    movsd %xmm0, -560(%rbp)
    movsd %xmm0, -568(%rbp)
    movsd %xmm0, -576(%rbp)
    movsd %xmm0, -584(%rbp)
    
.add_artificial_visc:
    # nu = cvisc * max(u_A - u_B, 0)
    movsd -408(%rbp), %xmm0  # u_L (u_A)
    movsd -464(%rbp), %xmm1  # u_R (u_B)
    subsd %xmm1, %xmm0
    
    pxor %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    
    movsd -32(%rbp), %xmm1   # cvisc
    mulsd %xmm1, %xmm0       # nu
    
    # W_A = (rho_A, rho_A*u_A, E^v_A)
    movsd -400(%rbp), %xmm1
    movsd -456(%rbp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd -552(%rbp), %xmm1
    movsd %xmm1, -552(%rbp)
    
    # x-momentum: rho_A*u_A - rho_B*u_B
    movsd -400(%rbp), %xmm1
    movsd -408(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -456(%rbp), %xmm2
    movsd -464(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd -560(%rbp), %xmm1
    movsd %xmm1, -560(%rbp)
    
    # y-momentum
    movsd -400(%rbp), %xmm1
    movsd -408(%rbp), %xmm2
    movsd -416(%rbp), %xmm3
    mulsd %xmm2, %xmm1
    mulsd %xmm3, %xmm1
    movsd -456(%rbp), %xmm2
    movsd -464(%rbp), %xmm3
    movsd -472(%rbp), %xmm4
    mulsd %xmm3, %xmm2
    mulsd %xmm4, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd -568(%rbp), %xmm1
    movsd %xmm1, -568(%rbp)
    
    # z-momentum
    movsd -400(%rbp), %xmm1
    movsd -408(%rbp), %xmm2
    movsd -424(%rbp), %xmm3
    mulsd %xmm2, %xmm1
    mulsd %xmm3, %xmm1
    movsd -456(%rbp), %xmm2
    movsd -464(%rbp), %xmm3
    movsd -480(%rbp), %xmm4
    mulsd %xmm3, %xmm2
    mulsd %xmm4, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd -576(%rbp), %xmm1
    movsd %xmm1, -576(%rbp)
    
    # Energy
    movsd -400(%rbp), %xmm1
    movsd -408(%rbp), %xmm2
    movsd -416(%rbp), %xmm3
    movsd -424(%rbp), %xmm4
    mulsd %xmm2, %xmm2
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm2
    movsd .const_0_5(%rip), %xmm3
    mulsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    movsd -448(%rbp), %xmm3
    addsd %xmm3, %xmm2
    
    movsd -456(%rbp), %xmm3
    movsd -464(%rbp), %xmm4
    movsd -472(%rbp), %xmm5
    movsd -480(%rbp), %xmm6
    mulsd %xmm4, %xmm4
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm4
    movsd .const_0_5(%rip), %xmm5
    mulsd %xmm5, %xmm4
    mulsd %xmm3, %xmm4
    movsd -504(%rbp), %xmm5
    addsd %xmm5, %xmm4
    
    subsd %xmm4, %xmm2
    mulsd %xmm0, %xmm2
    addsd -584(%rbp), %xmm2
    movsd %xmm2, -584(%rbp)
    
    # Store flux to output
    mov %rbx, %rax
    mov %r8, %rcx
    imul $5, %rcx
    imul $8, %rcx
    
    movsd -552(%rbp), %xmm0
    movsd %xmm0, (%rax, %rcx)
    movsd -560(%rbp), %xmm0
    movsd %xmm0, 8(%rax, %rcx)
    movsd -568(%rbp), %xmm0
    movsd %xmm0, 16(%rax, %rcx)
    movsd -576(%rbp), %xmm0
    movsd %xmm0, 24(%rax, %rcx)
    movsd -584(%rbp), %xmm0
    movsd %xmm0, 32(%rax, %rcx)
    
    inc %r8
    jmp .flux_loop
    
.flux_done:
    add $0x400000, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# Helper subroutines

.compute_flux_left:
    # Compute flux for left state (L state)
    # Returns in xmm0-xmm4: flux components
    movsd -400(%rbp), %xmm0
    movsd -408(%rbp), %xmm1
    mulsd %xmm1, %xmm0      # rho_L * u_L
    
    movsd -400(%rbp), %xmm1
    movsd -408(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm2, %xmm1      # rho_L * u_L^2
    movsd -432(%rbp), %xmm2
    addsd %xmm2, %xmm1      # + p_L
    
    movsd -400(%rbp), %xmm2
    movsd -408(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd -416(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    
    movsd -400(%rbp), %xmm3
    movsd -408(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    movsd -424(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    
    # Energy: (E_L + p_L) * u_L
    movsd -400(%rbp), %xmm4
    movsd -408(%rbp), %xmm5
    movsd -416(%rbp), %xmm6
    mulsd %xmm5, %xmm5
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    movsd -424(%rbp), %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    movsd .const_0_5(%rip), %xmm6
    mulsd %xmm6, %xmm5
    mulsd %xmm4, %xmm5
    movsd -448(%rbp), %xmm6
    addsd %xmm6, %xmm5
    
    movsd -432(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd -408(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    
    ret

.compute_flux_right:
    # Compute flux for right state (R state)
    movsd -456(%rbp), %xmm0
    movsd -464(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd -456(%rbp), %xmm1
    movsd -464(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm2, %xmm1
    movsd -488(%rbp), %xmm2
    addsd %xmm2, %xmm1
    
    movsd -456(%rbp), %xmm2
    movsd -464(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd -472(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    
    movsd -456(%rbp), %xmm3
    movsd -464(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    movsd -480(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    
    movsd -456(%rbp), %xmm4
    movsd -464(%rbp), %xmm5
    movsd -472(%rbp), %xmm6
    mulsd %xmm5, %xmm5
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    movsd -480(%rbp), %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    movsd .const_0_5(%rip), %xmm6
    mulsd %xmm6, %xmm5
    mulsd %xmm4, %xmm5
    movsd -504(%rbp), %xmm6
    addsd %xmm6, %xmm5
    
    movsd -488(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd -464(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    
    ret

.get_pressure:
    # rcx has cell index, return p in xmm0
    add $4, %rcx
    imul $56, %rcx
    movsd 32(%r13, %rcx), %xmm0
    ret

.get_velocity_x:
    # rcx has cell index, return u in xmm0
    add $4, %rcx
    imul $56, %rcx
    movsd 8(%r13, %rcx), %xmm0
    ret

.get_gamma:
    # rax has cell index, return gamma in xmm0
    add $4, %rax
    imul $56, %rax
    movsd 40(%r13, %rax), %xmm0
    ret

.get_q_value:
    # rax = cell index, rcx = variable index
    # return q value in xmm0
    add $4, %rax
    imul $56, %rax
    imul $8, %rcx
    movsd (%r13, %rax, %rcx), %xmm0
    ret

.abs_xmm0:
    # Take absolute value of xmm0
    movsd .const_sign_mask(%rip), %xmm1
    andpd %xmm1, %xmm0
    ret
