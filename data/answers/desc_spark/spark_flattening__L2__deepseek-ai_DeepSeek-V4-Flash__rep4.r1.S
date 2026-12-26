# spark_flattening.S
# void spark_flattening(long n, const double *q, double *flat)
# q: 7 doubles per cell, cells -3 to n+2, q[7*(i+3)+v]
# v: 0=density, 1=x-vel, 2=y-vel, 3=z-vel, 4=pressure, 5=gamma, 6=energy

    .text
    .globl spark_flattening
    .type spark_flattening, @function

spark_flattening:
    # rdi = n, rsi = q, rdx = flat
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Load constants
    movsd .L_eta(%rip), %xmm14      # 1e-99
    movsd .L_085(%rip), %xmm13      # 0.85
    movsd .L_075(%rip), %xmm12      # 0.75
    movsd .L_025(%rip), %xmm11      # 0.25
    movsd .L_one(%rip), %xmm10      # 1.0
    movsd .L_zero(%rip), %xmm9      # 0.0
    movsd .L_010(%rip), %xmm8       # 0.10
    movsd .L_050(%rip), %xmm7       # 0.50
    
    # Handle n <= 0 (shouldn't happen, but safe)
    testq %rdi, %rdi
    jle .L_done
    
    # Loop over i = 0 to n-1
    xorl %ecx, %ecx                 # i = 0
    
.L_loop_i:
    # Compute address of cell i: q + 7*(i+3)*8 = q + 56*(i+3) = q + 56*i + 168
    movq %rsi, %r11                 # base address of q
    leaq 168(%r11), %r11            # q + 168 (for i=0 cell 3)
    movq %rcx, %r10
    imulq $56, %r10, %r10           # 56*i
    addq %r10, %r11                 # r11 = address of cell i (density field)
    
    # Allocate space for f_{i-1}, f_i, f_{i+1}
    subq $24, %rsp
    
    # Compute f_{i-1}
    # j = i-1: need cells i-3, i-2, i-1, i, i+1
    # cell i-3 = cell_i - 3*56 = r11 - 168
    # cell i-2 = cell_i - 2*56 = r11 - 112
    # cell i-1 = cell_i - 56
    # cell i   = r11
    # cell i+1 = r11 + 56
    
    movq %r11, %r12                 # cell i
    subq $56, %r12                  # cell i-1
    movq %r12, %r13
    subq $56, %r13                  # cell i-2
    movq %r13, %r14
    subq $56, %r14                  # cell i-3
    movq %r12, %r15
    addq $112, %r15                 # cell i+1 (for j=i-1: j+1 = i)
    
    # For j = i-1: p_{j-1}=p_{i-2}, p_j=p_{i-1}, p_{j+1}=p_i
    # p_{j-2}=p_{i-3}, p_{j+2}=p_{i+1}
    
    # Δp_j = |p_{j+1} - p_{j-1}| = |p_i - p_{i-2}|
    movsd 32(%r11), %xmm0          # p_i
    movsd 32(%r13), %xmm1          # p_{i-2}
    subsd %xmm1, %xmm0
    andpd .L_abs_mask(%rip), %xmm0 # |Δp|
    movsd %xmm0, %xmm3             # save Δp
    
    # b_j = Δp / max(η, |p_{j+2} - p_{j-2}|) = Δp / max(η, |p_{i+1} - p_{i-3}|)
    movsd 32(%r15), %xmm1          # p_{i+1}
    movsd 32(%r14), %xmm2          # p_{i-3}
    subsd %xmm2, %xmm1
    andpd .L_abs_mask(%rip), %xmm1
    maxsd %xmm14, %xmm1            # max(η, ...)
    divsd %xmm1, %xmm0             # b_j
    
    # a_j = max(0, min(1, (0.85 - b_j) / 0.10))
    movsd %xmm0, %xmm1
    movsd .L_085(%rip), %xmm2
    subsd %xmm1, %xmm2             # 0.85 - b
    divsd %xmm8, %xmm2             # / 0.10
    maxsd %xmm9, %xmm2
    minsd %xmm10, %xmm2            # a_j
    
    # Z_j = Δp / (γ_j * p_j) = Δp / (γ_{i-1} * p_{i-1})
    movsd %xmm3, %xmm1            # Δp
    movsd 40(%r12), %xmm4         # γ_{i-1}
    movsd 32(%r12), %xmm5         # p_{i-1}
    mulsd %xmm5, %xmm4            # γ * p
    divsd %xmm4, %xmm1            # Z_j
    
    # Check u_{j+1} < u_{j-1} i.e., u_i < u_{i-2}
    movsd 8(%r11), %xmm3          # u_i
    movsd 8(%r13), %xmm4          # u_{i-2}
    ucomisd %xmm4, %xmm3
    jae .L_f1_jm1
    # Compute min(1, (0.75 - Z) / 0.50)
    movsd .L_075(%rip), %xmm3
    subsd %xmm1, %xmm3            # 0.75 - Z
    divsd %xmm7, %xmm3            # / 0.50
    maxsd %xmm9, %xmm3
    minsd %xmm10, %xmm3
    maxsd %xmm2, %xmm3            # f_j = max(a, ...)
    jmp .L_f_done_jm1
.L_f1_jm1:
    movsd %xmm10, %xmm3           # f_j = 1
.L_f_done_jm1:
    movsd %xmm3, (%rsp)           # store f_{i-1}
    
    # Compute f_i
    # j = i: need cells i-2, i-1, i, i+1, i+2
    # p_{j-2}=p_{i-2}, p_{j-1}=p_{i-1}, p_j=p_i, p_{j+1}=p_{i+1}, p_{j+2}=p_{i+2}
    
    movsd 32(%r13), %xmm0         # p_{i-2}
    movsd 32(%r12), %xmm1         # p_{i-1}
    movsd 32(%r11), %xmm2         # p_i
    movsd 32(%r15), %xmm3         # p_{i+1}
    leaq 56(%r15), %rax           # cell i+2 = r15 + 56
    movsd 32(%rax), %xmm4         # p_{i+2}
    
    # Δp = |p_{j+1} - p_{j-1}| = |p_{i+1} - p_{i-1}|
    movsd %xmm3, %xmm5
    subsd %xmm1, %xmm5
    andpd .L_abs_mask(%rip), %xmm5 # Δp
    movsd %xmm5, %xmm3             # save Δp
    
    # b = Δp / max(η, |p_{j+2} - p_{j-2}|) = Δp / max(η, |p_{i+2} - p_{i-2}|)
    movsd %xmm4, %xmm1
    subsd %xmm0, %xmm1
    andpd .L_abs_mask(%rip), %xmm1
    maxsd %xmm14, %xmm1
    divsd %xmm1, %xmm5             # b_j
    
    # a_j = max(0, min(1, (0.85 - b) / 0.10))
    movsd .L_085(%rip), %xmm0
    subsd %xmm5, %xmm0
    divsd %xmm8, %xmm0
    maxsd %xmm9, %xmm0
    minsd %xmm10, %xmm0            # a_j
    
    # Z_j = Δp / (γ_j * p_j) = Δp / (γ_i * p_i)
    movsd %xmm3, %xmm1             # Δp
    movsd 40(%r11), %xmm4         # γ_i
    movsd 32(%r11), %xmm5         # p_i
    mulsd %xmm5, %xmm4
    divsd %xmm4, %xmm1             # Z_j
    
    # Check u_{j+1} < u_{j-1} i.e., u_{i+1} < u_{i-1}
    movsd 8(%r15), %xmm3          # u_{i+1}
    movsd 8(%r12), %xmm4          # u_{i-1}
    ucomisd %xmm4, %xmm3
    jae .L_f1_j
    movsd .L_075(%rip), %xmm3
    subsd %xmm1, %xmm3
    divsd %xmm7, %xmm3
    maxsd %xmm9, %xmm3
    minsd %xmm10, %xmm3
    maxsd %xmm0, %xmm3
    jmp .L_f_done_j
.L_f1_j:
    movsd %xmm10, %xmm3
.L_f_done_j:
    movsd %xmm3, 8(%rsp)           # store f_i
    
    # Compute f_{i+1}
    # j = i+1: need cells i-1, i, i+1, i+2, i+3
    # p_{j-2}=p_{i-1}, p_{j-1}=p_i, p_j=p_{i+1}, p_{j+1}=p_{i+2}, p_{j+2}=p_{i+3}
    
    movsd 32(%r12), %xmm0         # p_{i-1}
    movsd 32(%r11), %xmm1         # p_i
    movsd 32(%r15), %xmm2         # p_{i+1}
    leaq 56(%r15), %rax           # cell i+2
    movsd 32(%rax), %xmm3         # p_{i+2}
    leaq 112(%r15), %rax          # cell i+3
    movsd 32(%rax), %xmm4         # p_{i+3}
    
    # Δp = |p_{j+1} - p_{j-1}| = |p_{i+2} - p_i|
    movsd %xmm3, %xmm5
    subsd %xmm1, %xmm5
    andpd .L_abs_mask(%rip), %xmm5 # Δp
    movsd %xmm5, %xmm3             # save Δp
    
    # b = Δp / max(η, |p_{j+2} - p_{j-2}|) = Δp / max(η, |p_{i+3} - p_{i-1}|)
    movsd %xmm4, %xmm1
    subsd %xmm0, %xmm1
    andpd .L_abs_mask(%rip), %xmm1
    maxsd %xmm14, %xmm1
    divsd %xmm1, %xmm5             # b_j
    
    # a_j = max(0, min(1, (0.85 - b) / 0.10))
    movsd .L_085(%rip), %xmm0
    subsd %xmm5, %xmm0
    divsd %xmm8, %xmm0
    maxsd %xmm9, %xmm0
    minsd %xmm10, %xmm0            # a_j
    
    # Z_j = Δp / (γ_j * p_j) = Δp / (γ_{i+1} * p_{i+1})
    movsd %xmm3, %xmm1             # Δp
    movsd 40(%r15), %xmm4         # γ_{i+1}
    movsd 32(%r15), %xmm5         # p_{i+1}
    mulsd %xmm5, %xmm4
    divsd %xmm4, %xmm1             # Z_j
    
    # Check u_{j+1} < u_{j-1} i.e., u_{i+2} < u_i
    leaq 56(%r15), %rax           # cell i+2
    movsd 8(%rax), %xmm3          # u_{i+2}
    movsd 8(%r11), %xmm4          # u_i
    ucomisd %xmm4, %xmm3
    jae .L_f1_jp1
    movsd .L_075(%rip), %xmm3
    subsd %xmm1, %xmm3
    divsd %xmm7, %xmm3
    maxsd %xmm9, %xmm3
    minsd %xmm10, %xmm3
    maxsd %xmm0, %xmm3
    jmp .L_f_done_jp1
.L_f1_jp1:
    movsd %xmm10, %xmm3
.L_f_done_jp1:
    movsd %xmm3, 16(%rsp)          # store f_{i+1}
    
    # flat_i = min(f_{i-1}, f_i, f_{i+1})
    movsd (%rsp), %xmm0
    minsd 8(%rsp), %xmm0
    minsd 16(%rsp), %xmm0
    movsd %xmm0, (%rdx,%rcx,8)     # store to flat[i]
    
    addq $24, %rsp                 # free stack space
    
    incq %rcx
    cmpq %rdi, %rcx
    jl .L_loop_i
    
.L_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 16
.L_abs_mask: .octa 0x7fffffffffffffff7fffffffffffffff  # sign mask for double
.L_eta: .double 1e-99
.L_085: .double 0.85
.L_075: .double 0.75
.L_025: .double 0.25
.L_010: .double 0.10
.L_050: .double 0.50
.L_one: .double 1.0
.L_zero: .double 0.0

.size spark_flattening, .-spark_flattening
