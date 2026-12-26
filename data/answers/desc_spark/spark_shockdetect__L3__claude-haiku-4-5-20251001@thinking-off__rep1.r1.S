.text
.globl spark_shockdetect

spark_shockdetect:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (long)
    # rsi = q (const double *)
    # xmm0 = tiny (double)
    # rdx = shock (long *)
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save arguments
    movq %rdi, %r12            # r12 = n
    movq %rsi, %r13            # r13 = q
    movsd %xmm0, %xmm15        # xmm15 = tiny
    movq %rdx, %r14            # r14 = shock
    
    # Check n >= 1
    cmpq $1, %r12
    jl .done
    
    xorq %r15, %r15            # r15 = cell index i
    
.loop_cells:
    cmpq %r12, %r15
    jge .done
    
    # Access cells i-1, i, i+1
    # Cell index to q offset: cell j has offset 7*8*(j+1) = 56*(j+1)
    
    # Get cell i-1 (j = i-1, offset = 56*i)
    movq %r15, %rax
    imulq $56, %rax
    leaq (%r13, %rax), %rbx    # rbx points to cell i-1
    
    # Get cell i (j = i, offset = 56*(i+1))
    movq %r15, %rax
    addq $1, %rax
    imulq $56, %rax
    leaq (%r13, %rax), %rcx    # rcx points to cell i
    
    # Get cell i+1 (j = i+1, offset = 56*(i+2))
    movq %r15, %rax
    addq $2, %rax
    imulq $56, %rax
    leaq (%r13, %rax), %r8     # r8 points to cell i+1
    
    # Extract pressures (offset 32 = 4*8)
    movsd 32(%rbx), %xmm1      # p_{i-1}
    movsd 32(%rcx), %xmm2      # p_i
    movsd 32(%r8), %xmm3       # p_{i+1}
    
    # Find minimum pressure
    movsd %xmm1, %xmm4
    minsd %xmm2, %xmm4
    minsd %xmm3, %xmm4         # xmm4 = min(p_{i-1}, p_i, p_{i+1})
    
    # Compute pressure difference: |p_{i+1} - p_{i-1}|
    movsd %xmm3, %xmm5
    subsd %xmm1, %xmm5         # xmm5 = p_{i+1} - p_{i-1}
    
    # Take absolute value using andpd with mask
    movsd .abs_mask(%rip), %xmm6
    andpd %xmm6, %xmm5         # xmm5 = |p_{i+1} - p_{i-1}|
    
    # Divide by 2
    movsd .half(%rip), %xmm6
    mulsd %xmm6, %xmm5         # xmm5 = |p_{i+1} - p_{i-1}| / 2
    
    # Multiply min pressure by 0.5
    movsd .half(%rip), %xmm7
    mulsd %xmm4, %xmm7         # xmm7 = 0.5 * min_p
    
    # Condition 1: xmm5 >= xmm7
    comisd %xmm7, %xmm5
    jb .not_shock
    
    # Extract velocities (offset 8 = 1*8)
    movsd 8(%rbx), %xmm8       # u_{i-1}
    movsd 8(%r8), %xmm9        # u_{i+1}
    
    # Compute velocity difference: u_{i+1} - u_{i-1}
    movsd %xmm9, %xmm10
    subsd %xmm8, %xmm10        # xmm10 = u_{i+1} - u_{i-1}
    
    # Divide by 2
    movsd .half(%rip), %xmm11
    mulsd %xmm11, %xmm10       # xmm10 = (u_{i+1} - u_{i-1}) / 2
    
    # Compute sound speeds
    # c = sqrt(gamma * p / max(rho, tiny))
    
    # Extract densities and gammas
    movsd (%rbx), %xmm1        # rho_{i-1}
    movsd (%rcx), %xmm2        # rho_i
    movsd (%r8), %xmm3         # rho_{i+1}
    
    movsd 40(%rbx), %xmm4      # gamma_{i-1}
    movsd 40(%rcx), %xmm5      # gamma_i
    movsd 40(%r8), %xmm6       # gamma_{i+1}
    
    # Compute sound speeds
    # c_{i-1}
    movsd %xmm1, %xmm7
    maxsd %xmm15, %xmm7        # max(rho_{i-1}, tiny)
    movsd 32(%rbx), %xmm11     # p_{i-1}
    mulsd %xmm4, %xmm11        # gamma_{i-1} * p_{i-1}
    divsd %xmm7, %xmm11        # (gamma_{i-1} * p_{i-1}) / max(rho_{i-1}, tiny)
    sqrtsd %xmm11, %xmm11      # c_{i-1} = sqrt(...)
    
    # c_i
    movsd %xmm2, %xmm7
    maxsd %xmm15, %xmm7        # max(rho_i, tiny)
    movsd 32(%rcx), %xmm12     # p_i
    mulsd %xmm5, %xmm12        # gamma_i * p_i
    divsd %xmm7, %xmm12        # (gamma_i * p_i) / max(rho_i, tiny)
    sqrtsd %xmm12, %xmm12      # c_i = sqrt(...)
    
    # c_{i+1}
    movsd %xmm3, %xmm7
    maxsd %xmm15, %xmm7        # max(rho_{i+1}, tiny)
    movsd 32(%r8), %xmm13      # p_{i+1}
    mulsd %xmm6, %xmm13        # gamma_{i+1} * p_{i+1}
    divsd %xmm7, %xmm13        # (gamma_{i+1} * p_{i+1}) / max(rho_{i+1}, tiny)
    sqrtsd %xmm13, %xmm13      # c_{i+1} = sqrt(...)
    
    # Find minimum sound speed
    movsd %xmm11, %xmm14
    minsd %xmm12, %xmm14
    minsd %xmm13, %xmm14       # xmm14 = min(c_{i-1}, c_i, c_{i+1})
    
    # Multiply by -0.1
    movsd .neg_tenth(%rip), %xmm7
    mulsd %xmm7, %xmm14        # xmm14 = -0.1 * min_c
    
    # Condition 2: xmm10 <= xmm14
    comisd %xmm14, %xmm10
    ja .not_shock
    
    # Both conditions satisfied: set shock[i] = 1
    movq $1, (%r14, %r15, 8)
    jmp .next_cell
    
.not_shock:
    # Set shock[i] = 0
    movq $0, (%r14, %r15, 8)
    
.next_cell:
    incq %r15
    jmp .loop_cells
    
.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .data
.align 8
.half:
    .double 0.5
.neg_tenth:
    .double -0.1
.abs_mask:
    .quad 0x7fffffffffffffff
