.section .text
.globl spark_shockdetect
.type spark_shockdetect, @function

spark_shockdetect:
    # rdi = n
    # rsi = q
    # xmm0 = tiny
    # rdx = shock
    
    push %rbp
    mov %rsp, %rbp
    sub $32, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12              # r12 = n
    mov %rsi, %r13              # r13 = q
    mov %rdx, %r14              # r14 = shock
    movsd %xmm0, -8(%rbp)       # [rbp-8] = tiny
    
    cmp $1, %r12
    jl .Ldone
    
    xor %r8, %r8                # i = 0
    
.Lloop:
    cmp %r8, %r12
    jge .Ldone
    
    # Cell indices in q array: cell j has values at q[7*(j+1) + offset]
    # We need cells i-1, i, i+1 where i ranges from 0 to n-1
    # But q has cells -1 to n, so:
    # cell i-1 is at index 7*((i-1)+1) = 7*i
    # cell i is at index 7*((i)+1) = 7*(i+1)
    # cell i+1 is at index 7*((i+1)+1) = 7*(i+2)
    
    mov %r8, %r9                # r9 = i
    
    # Load pressures: offset 5 in each cell (0-indexed from start of cell)
    # p[i-1] at q[7*i + 5]
    lea (%r13), %rax
    mov %r9, %rbx
    imul $56, %rbx              # 7*i*8 (in bytes)
    movsd 40(%rax, %rbx, 1), %xmm1      # p[i-1], 5*8=40
    
    # p[i] at q[7*(i+1) + 5]
    mov %r9, %rbx
    add $1, %rbx
    imul $56, %rbx              # 7*(i+1)*8
    movsd 40(%rax, %rbx, 1), %xmm2      # p[i]
    
    # p[i+1] at q[7*(i+2) + 5]
    mov %r9, %rbx
    add $2, %rbx
    imul $56, %rbx              # 7*(i+2)*8
    movsd 40(%rax, %rbx, 1), %xmm3      # p[i+1]
    
    # Find min pressure among the three
    movsd %xmm1, %xmm4          # min_p = p[i-1]
    cmpsd $1, %xmm2, %xmm4      # if p[i] < min_p (cmpsd compares xmm4 < xmm2)
    jz .Lp_skip1
    movsd %xmm2, %xmm4          # min_p = p[i]
.Lp_skip1:
    cmpsd $1, %xmm3, %xmm4      # if p[i+1] < min_p
    jz .Lp_skip2
    movsd %xmm3, %xmm4          # min_p = p[i+1]
.Lp_skip2:
    
    movsd %xmm4, %xmm10         # xmm10 = min_pressure
    
    # Calculate |p[i+1] - p[i-1]| / 2
    movsd %xmm3, %xmm4
    subsd %xmm1, %xmm4          # p[i+1] - p[i-1]
    # Absolute value
    andpd .Lmask_abs(%rip), %xmm4
    mulsd .Lhalf(%rip), %xmm4   # |p[i+1] - p[i-1]| / 2
    
    # Condition 1: |p[i+1] - p[i-1]| / 2 >= 0.5 * min_pressure
    movsd %xmm10, %xmm5
    mulsd .Lhalf(%rip), %xmm5   # 0.5 * min_p
    cmpsd $2, %xmm5, %xmm4      # compare xmm4 >= xmm5
    movmskpd %xmm4, %r10
    test $1, %r10
    jz .Lno_shock
    
    # Load velocities and densities
    mov %r9, %rbx
    imul $56, %rbx
    movsd 8(%rax, %rbx, 1), %xmm1       # u[i-1], offset 1*8=8
    movsd 0(%rax, %rbx, 1), %xmm4       # rho[i-1], offset 0
    movsd 32(%rax, %rbx, 1), %xmm7      # gamma[i-1], offset 4*8=32
    movsd 40(%rax, %rbx, 1), %xmm11     # p[i-1]
    
    mov %r9, %rbx
    add $1, %rbx
    imul $56, %rbx
    movsd 8(%rax, %rbx, 1), %xmm2       # u[i]
    movsd 0(%rax, %rbx, 1), %xmm5       # rho[i]
    movsd 32(%rax, %rbx, 1), %xmm8      # gamma[i]
    movsd 40(%rax, %rbx, 1), %xmm12     # p[i]
    
    mov %r9, %rbx
    add $2, %rbx
    imul $56, %rbx
    movsd 8(%rax, %rbx, 1), %xmm3       # u[i+1]
    movsd 0(%rax, %rbx, 1), %xmm6       # rho[i+1]
    movsd 32(%rax, %rbx, 1), %xmm9      # gamma[i+1]
    movsd 40(%rax, %rbx, 1), %xmm13     # p[i+1]
    
    # Calculate sound speeds with max(rho, tiny)
    movsd -8(%rbp), %xmm14      # tiny
    
    # cs[i-1] = sqrt(gamma[i-1] * p[i-1] / max(rho[i-1], tiny))
    movsd %xmm4, %xmm15         # rho[i-1]
    cmpsd $2, %xmm14, %xmm15    # if rho >= tiny
    jnz .Lcs_i_minus_1_use_rho
    movsd %xmm14, %xmm4         # use tiny
.Lcs_i_minus_1_use_rho:
    movsd %xmm7, %xmm15
    mulsd %xmm11, %xmm15        # gamma * p
    divsd %xmm4, %xmm15         # / rho_eff
    sqrtsd %xmm15, %xmm4        # cs[i-1]
    
    # cs[i] = sqrt(gamma[i] * p[i] / max(rho[i], tiny))
    movsd %xmm5, %xmm15         # rho[i]
    cmpsd $2, %xmm14, %xmm15    # if rho >= tiny
    jnz .Lcs_i_use_rho
    movsd %xmm14, %xmm5         # use tiny
.Lcs_i_use_rho:
    movsd %xmm8, %xmm15
    mulsd %xmm12, %xmm15        # gamma * p
    divsd %xmm5, %xmm15         # / rho_eff
    sqrtsd %xmm15, %xmm5        # cs[i]
    
    # cs[i+1] = sqrt(gamma[i+1] * p[i+1] / max(rho[i+1], tiny))
    movsd %xmm6, %xmm15         # rho[i+1]
    cmpsd $2, %xmm14, %xmm15    # if rho >= tiny
    jnz .Lcs_i_plus_1_use_rho
    movsd %xmm14, %xmm6         # use tiny
.Lcs_i_plus_1_use_rho:
    movsd %xmm9, %xmm15
    mulsd %xmm13, %xmm15        # gamma * p
    divsd %xmm6, %xmm15         # / rho_eff
    sqrtsd %xmm15, %xmm6        # cs[i+1]
    
    # Find min sound speed
    movsd %xmm4, %xmm7          # min_cs = cs[i-1]
    cmpsd $1, %xmm5, %xmm7      # if cs[i] < min_cs
    jz .Lcs_skip1
    movsd %xmm5, %xmm7          # min_cs = cs[i]
.Lcs_skip1:
    cmpsd $1, %xmm6, %xmm7      # if cs[i+1] < min_cs
    jz .Lcs_skip2
    movsd %xmm6, %xmm7          # min_cs = cs[i+1]
.Lcs_skip2:
    
    # Calculate (u[i+1] - u[i-1]) / 2
    movsd %xmm3, %xmm4
    subsd %xmm1, %xmm4          # u[i+1] - u[i-1]
    mulsd .Lhalf(%rip), %xmm4   # / 2
    
    # Condition 2: (u[i+1] - u[i-1])/2 <= -0.1 * min_cs
    movsd .Lneg_tenth(%rip), %xmm5
    mulsd %xmm7, %xmm5          # -0.1 * min_cs
    cmpsd $2, %xmm4, %xmm5      # compare xmm4 <= xmm5
    movmskpd %xmm4, %r10
    test $1, %r10
    jz .Lno_shock
    
    # Both conditions met
    movq $1, (%r14, %r8, 8)
    jmp .Lnext_cell
    
.Lno_shock:
    movq $0, (%r14, %r8, 8)
    
.Lnext_cell:
    inc %r8
    jmp .Lloop
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $32, %rsp
    pop %rbp
    ret

.section .rodata
.Lhalf:
    .double 0.5
.Lneg_tenth:
    .double -0.1
.Lmask_abs:
    .quad 0x7fffffffffffffff
