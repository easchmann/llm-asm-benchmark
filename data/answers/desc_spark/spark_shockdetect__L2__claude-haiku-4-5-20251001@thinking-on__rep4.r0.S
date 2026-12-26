.section .rodata
.align 8
.L_half: .double 0.5
.L_minus_one: .double -1.0
.L_neg_0_1: .double -0.1
.L_0_5: .double 0.5

.text
.globl spark_shockdetect
spark_shockdetect:
    # Arguments: rdi=n, rsi=q, xmm0=tiny, rcx=shock
    
    push %rbx
    
    # Save tiny in xmm15 for reuse throughout loop
    movsd %xmm0, %xmm15
    
    xor %rbx, %rbx                  # i = 0
    
.loop:
    cmp %rdi, %rbx
    jge .finish
    
    # Calculate base offset: 56*i (each cell has 7 doubles = 56 bytes)
    # Cell j is at offset 56*(j+1) from q
    # Cell i-1 is at 56*i, cell i at 56*(i+1), cell i+1 at 56*(i+2)
    mov %rbx, %r8
    imul $56, %r8
    
    # Load density values for cells i-1, i, i+1
    movsd 0(%rsi, %r8), %xmm0      # rho_{i-1}
    movsd 56(%rsi, %r8), %xmm1     # rho_i
    movsd 112(%rsi, %r8), %xmm2    # rho_{i+1}
    
    # Load x-velocity values (offset 8 within cell)
    movsd 8(%rsi, %r8), %xmm3      # u_{i-1}
    movsd 64(%rsi, %r8), %xmm4     # u_i
    movsd 120(%rsi, %r8), %xmm5    # u_{i+1}
    
    # Load pressure values (offset 32 within cell)
    movsd 32(%rsi, %r8), %xmm6     # p_{i-1}
    movsd 88(%rsi, %r8), %xmm7     # p_i
    movsd 144(%rsi, %r8), %xmm8    # p_{i+1}
    
    # Load gamma values (offset 40 within cell)
    movsd 40(%rsi, %r8), %xmm9     # gamma_{i-1}
    movsd 96(%rsi, %r8), %xmm10    # gamma_i
    movsd 152(%rsi, %r8), %xmm11   # gamma_{i+1}
    
    # Compute p_min = min(p_{i-1}, p_i, p_{i+1})
    movsd %xmm6, %xmm12
    minsd %xmm7, %xmm12
    minsd %xmm8, %xmm12
    
    # Compute c_{i-1} = sqrt(gamma_{i-1} * p_{i-1} / max(rho_{i-1}, tiny))
    movsd %xmm0, %xmm13
    maxsd %xmm15, %xmm13
    movsd %xmm9, %xmm14
    mulsd %xmm6, %xmm14
    divsd %xmm13, %xmm14
    sqrtsd %xmm14, %xmm14
    movsd %xmm14, %xmm0            # store c_{i-1}
    
    # Compute c_i
    movsd %xmm1, %xmm13
    maxsd %xmm15, %xmm13
    movsd %xmm10, %xmm14
    mulsd %xmm7, %xmm14
    divsd %xmm13, %xmm14
    sqrtsd %xmm14, %xmm14
    movsd %xmm14, %xmm1            # store c_i
    
    # Compute c_{i+1}
    movsd %xmm2, %xmm13
    maxsd %xmm15, %xmm13
    movsd %xmm11, %xmm14
    mulsd %xmm8, %xmm14
    divsd %xmm13, %xmm14
    sqrtsd %xmm14, %xmm14
    movsd %xmm14, %xmm2            # store c_{i+1}
    
    # Compute c_min = min(c_{i-1}, c_i, c_{i+1})
    minsd %xmm1, %xmm0
    minsd %xmm2, %xmm0
    
    # Compute D_i = 0.5 * (u_{i+1} - u_{i-1})
    movsd %xmm5, %xmm13
    subsd %xmm3, %xmm13
    mulsd .L_half(%rip), %xmm13
    
    # Compute G_i = 0.5 * (p_{i+1} - p_{i-1}) (before absolute value)
    movsd %xmm8, %xmm14
    subsd %xmm6, %xmm14
    mulsd .L_half(%rip), %xmm14
    
    # Get absolute value of G_i: if G_i < 0, negate it
    xorpd %xmm1, %xmm1             # xmm1 = 0.0
    comisd %xmm1, %xmm14           # compare G_i with 0
    jae .abs_done                  # if G_i >= 0, skip negation
    mulsd .L_minus_one(%rip), %xmm14  # negate G_i
.abs_done:
    
    # Check condition 1: |G_i| >= 0.5 * p_min
    movsd .L_0_5(%rip), %xmm1
    mulsd %xmm12, %xmm1            # xmm1 = 0.5 * p_min
    comisd %xmm1, %xmm14           # compare |G_i| with 0.5*p_min
    jb .shock_zero                 # if |G_i| < 0.5*p_min, shock[i] = 0
    
    # Check condition 2: D_i <= -0.1 * c_min
    movsd .L_neg_0_1(%rip), %xmm1
    mulsd %xmm0, %xmm1             # xmm1 = -0.1 * c_min
    comisd %xmm1, %xmm13           # compare D_i with -0.1*c_min
    ja .shock_zero                 # if D_i > -0.1*c_min, shock[i] = 0
    
    # Both conditions true: shock[i] = 1
    movq $1, (%rcx, %rbx, 8)
    jmp .next_iter
    
.shock_zero:
    movq $0, (%rcx, %rbx, 8)
    
.next_iter:
    inc %rbx
    jmp .loop
    
.finish:
    pop %rbx
    ret
