.text
.globl spark_shockdetect

spark_shockdetect:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (long)
    # rsi = q (const double *)
    # xmm0 = tiny (double)
    # rdx = shock (long *)
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Save arguments
    mov r12, rdi            # r12 = n
    mov r13, rsi            # r13 = q
    movsd xmm15, xmm0       # xmm15 = tiny
    mov r14, rdx            # r14 = shock
    
    # Check n >= 1
    cmp r12, 1
    jl .done
    
    xor r15, r15            # r15 = cell index i
    
.loop_cells:
    cmp r15, r12
    jge .done
    
    # Access cells i-1, i, i+1
    # Cell index to q offset: cell j has offset 7*8*(j+1) = 56*(j+1)
    
    # Get cell i-1 (j = i-1, offset = 56*i)
    mov rax, r15
    imul rax, 56
    lea rbx, [r13 + rax]    # rbx points to cell i-1
    
    # Get cell i (j = i, offset = 56*(i+1))
    mov rax, r15
    add rax, 1
    imul rax, 56
    lea rcx, [r13 + rax]    # rcx points to cell i
    
    # Get cell i+1 (j = i+1, offset = 56*(i+2))
    mov rax, r15
    add rax, 2
    imul rax, 56
    lea r8, [r13 + rax]     # r8 points to cell i+1
    
    # Extract pressures (offset 32 = 4*8)
    movsd xmm1, [rbx + 32]  # p_{i-1}
    movsd xmm2, [rcx + 32]  # p_i
    movsd xmm3, [r8 + 32]   # p_{i+1}
    
    # Find minimum pressure
    movsd xmm4, xmm1
    minsd xmm4, xmm2
    minsd xmm4, xmm3        # xmm4 = min(p_{i-1}, p_i, p_{i+1})
    
    # Compute pressure difference: |p_{i+1} - p_{i-1}|
    movsd xmm5, xmm3
    subsd xmm5, xmm1        # xmm5 = p_{i+1} - p_{i-1}
    abssd xmm5              # xmm5 = |p_{i+1} - p_{i-1}|
    
    # Divide by 2
    movsd xmm6, [.half]
    mulsd xmm5, xmm6        # xmm5 = |p_{i+1} - p_{i-1}| / 2
    
    # Multiply min pressure by 0.5
    movsd xmm7, [.half]
    mulsd xmm7, xmm4        # xmm7 = 0.5 * min_p
    
    # Condition 1: xmm5 >= xmm7
    comisd xmm5, xmm7
    jb .not_shock
    
    # Extract velocities (offset 8 = 1*8)
    movsd xmm8, [rbx + 8]   # u_{i-1}
    movsd xmm9, [r8 + 8]    # u_{i+1}
    
    # Compute velocity difference: u_{i+1} - u_{i-1}
    movsd xmm10, xmm9
    subsd xmm10, xmm8       # xmm10 = u_{i+1} - u_{i-1}
    
    # Divide by 2
    movsd xmm11, [.half]
    mulsd xmm10, xmm11      # xmm10 = (u_{i+1} - u_{i-1}) / 2
    
    # Compute sound speeds
    # c = sqrt(gamma * p / max(rho, tiny))
    
    # Extract densities and gammas
    movsd xmm1, [rbx]       # rho_{i-1}
    movsd xmm2, [rcx]       # rho_i
    movsd xmm3, [r8]        # rho_{i+1}
    
    movsd xmm4, [rbx + 40]  # gamma_{i-1}
    movsd xmm5, [rcx + 40]  # gamma_i
    movsd xmm6, [r8 + 40]   # gamma_{i+1}
    
    # Compute sound speeds
    # c_{i-1}
    movsd xmm7, xmm1
    maxsd xmm7, xmm15       # max(rho_{i-1}, tiny)
    movsd xmm11, [rbx + 32] # p_{i-1}
    mulsd xmm11, xmm4       # gamma_{i-1} * p_{i-1}
    divsd xmm11, xmm7       # (gamma_{i-1} * p_{i-1}) / max(rho_{i-1}, tiny)
    sqrtsd xmm11            # c_{i-1} = sqrt(...)
    
    # c_i
    movsd xmm7, xmm2
    maxsd xmm7, xmm15       # max(rho_i, tiny)
    movsd xmm12, [rcx + 32] # p_i
    mulsd xmm12, xmm5       # gamma_i * p_i
    divsd xmm12, xmm7       # (gamma_i * p_i) / max(rho_i, tiny)
    sqrtsd xmm12            # c_i = sqrt(...)
    
    # c_{i+1}
    movsd xmm7, xmm3
    maxsd xmm7, xmm15       # max(rho_{i+1}, tiny)
    movsd xmm13, [r8 + 32]  # p_{i+1}
    mulsd xmm13, xmm6       # gamma_{i+1} * p_{i+1}
    divsd xmm13, xmm7       # (gamma_{i+1} * p_{i+1}) / max(rho_{i+1}, tiny)
    sqrtsd xmm13            # c_{i+1} = sqrt(...)
    
    # Find minimum sound speed
    movsd xmm14, xmm11
    minsd xmm14, xmm12
    minsd xmm14, xmm13      # xmm14 = min(c_{i-1}, c_i, c_{i+1})
    
    # Multiply by -0.1
    movsd xmm7, [.neg_tenth]
    mulsd xmm14, xmm7       # xmm14 = -0.1 * min_c
    
    # Condition 2: xmm10 <= xmm14
    comisd xmm10, xmm14
    ja .not_shock
    
    # Both conditions satisfied: set shock[i] = 1
    mov qword [r14 + r15*8], 1
    jmp .next_cell
    
.not_shock:
    # Set shock[i] = 0
    mov qword [r14 + r15*8], 0
    
.next_cell:
    inc r15
    jmp .loop_cells
    
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

# Helper macro for absolute value
.macro abssd xmm_reg
    movsd xmm7, [.abs_mask]
    andpd \xmm_reg, xmm7
.endm

.section .data
.align 8
.half:
    .double 0.5
.neg_tenth:
    .double -0.1
.abs_mask:
    .quad 0x7fffffffffffffff
