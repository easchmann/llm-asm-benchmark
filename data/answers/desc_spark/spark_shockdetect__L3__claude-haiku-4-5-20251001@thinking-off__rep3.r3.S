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
    
    mov %r8, %r9                # r9 = i
    
    # Load pressures: offset 5*8=40 bytes in each cell
    # cell i-1 is at q[7*i], so at byte offset 7*i*8
    # cell i is at q[7*(i+1)], so at byte offset 7*(i+1)*8
    # cell i+1 is at q[7*(i+2)], so at byte offset 7*(i+2)*8
    
    # p[i-1]
    mov %r9, %rbx
    imul $56, %rbx              # 7*i*8
    movsd 40(%r13, %rbx, 1), %xmm1      # p[i-1]
    
    # p[i]
    mov %r9, %rbx
    add $1, %rbx
    imul $56, %rbx
    movsd 40(%r13, %rbx, 1), %xmm2      # p[i]
    
    # p[i+1]
    mov %r9, %rbx
    add $2, %rbx
    imul $56, %rbx
    movsd 40(%r13, %rbx, 1), %xmm3      # p[i+1]
    
    # Find min pressure
    movsd %xmm1, %xmm4
    movsd %xmm2, %xmm5
    cmpsd $1, %xmm5, %xmm4      # xmm4 = (xmm4 < xmm5) ? all 1s : 0
    andpd %xmm4, %xmm5
    andnpd %xmm4, %xmm2
    orpd %xmm5, %xmm2           # xmm2 = min(xmm1, xmm2)
    
    movsd %xmm2, %xmm4
    movsd %xmm3, %xmm5
    cmpsd $1, %xmm5, %xmm4      # xmm4 = (xmm4 < xmm5) ? all 1s : 0
    andpd %xmm4, %xmm5
    andnpd %xmm4, %xmm3
    orpd %xmm5, %xmm3           # xmm3 = min(xmm2, xmm3)
    
    movsd %xmm3, %xmm10         # xmm10 = min_pressure
    
    # Calculate |p[i+1] - p[i-1]| / 2
    movsd %xmm1, %xmm4
    subsd %xmm3, %xmm4
    andpd .Lmask_abs(%rip), %xmm4
    mulsd .Lhalf(%rip), %xmm4   # |p[i+1] - p[i-1]| / 2
    
    # Threshold 1: 0.5 * min_pressure
    movsd %xmm10, %xmm5
    mulsd .Lhalf(%rip), %xmm5   # 0.5 * min_p
    
    # Condition 1: |p[i+1] - p[i-1]| / 2 >= 0.5 * min_pressure
    cmpsd $2, %xmm5, %xmm4      # xmm4 = (xmm4 >= xmm5) ? all 1s : 0
    movmskpd %xmm4, %r10
    test $1, %r10
    jz .Lno_shock
    
    # Load data for sound speed calculation
    # rho[i-1]
    mov %r9, %rbx
    imul $56, %rbx
    movsd 0(%r13, %rbx, 1), %xmm1       # rho[i-1]
    movsd 8(%r13, %rbx, 1), %xmm4       # u[i-1]
    movsd 32(%r13, %rbx, 1), %xmm7      # gamma[i-1]
    
    # rho[i]
    mov %r9, %rbx
    add $1, %rbx
    imul $56, %rbx
    movsd 0(%r13, %rbx, 1), %xmm2       # rho[i]
    movsd 8(%r13, %rbx, 1), %xmm5       # u[i]
    movsd 32(%r13, %rbx, 1), %xmm8      # gamma[i]
    
    # rho[i+1]
    mov %r9, %rbx
    add $2, %rbx
    imul $56, %rbx
    movsd 0(%r13, %rbx, 1), %xmm3       # rho[i+1]
    movsd 8(%r13, %rbx, 1), %xmm6       # u[i+1]
    movsd 32(%r13, %rbx, 1), %xmm9      # gamma[i+1]
    
    # Get tiny
    movsd -8(%rbp), %xmm14      # tiny
    
    # Reload pressures for sound speed calc
    mov %r9, %rbx
    imul $56, %rbx
    movsd 40(%r13, %rbx, 1), %xmm11     # p[i-1]
    
    mov %r9, %rbx
    add $1, %rbx
    imul $56, %rbx
    movsd 40(%r13, %rbx, 1), %xmm12     # p[i]
    
    mov %r9, %rbx
    add $2, %rbx
    imul $56, %rbx
    movsd 40(%r13, %rbx, 1), %xmm13     # p[i+1]
    
    # Calculate cs[i-1] = sqrt(gamma[i-1] * p[i-1] / max(rho[i-1], tiny))
    movsd %xmm1, %xmm15         # rho[i-1]
    cmpsd $2, %xmm14, %xmm15    # rho >= tiny?
    movmskpd %xmm15, %r10
    test $1, %r10
    jnz .Lcs0_use_rho
    movsd %xmm14, %xmm1         # use tiny
.Lcs0_use_rho:
    movsd %xmm7, %xmm15
    mulsd %xmm11, %xmm15        # gamma * p
    divsd %xmm1, %xmm15         # / rho_eff
    sqrtsd %xmm15, %xmm1        # cs[i-1]
    
    # Calculate cs[i]
    movsd %xmm2, %xmm15         # rho[i]
    cmpsd $2, %xmm14, %xmm15    # rho >= tiny?
    movmskpd %xmm15, %r10
    test $1, %r10
    jnz .Lcs1_use_rho
    movsd %xmm14, %xmm2         # use tiny
.Lcs1_use_rho:
    movsd %xmm8, %xmm15
    mulsd %xmm12, %xmm15        # gamma * p
    divsd %xmm2, %xmm15         # / rho_eff
    sqrtsd %xmm15, %xmm2        # cs[i]
    
    # Calculate cs[i+1]
    movsd %xmm3, %xmm15         # rho[i+1]
    cmpsd $2, %xmm14, %xmm15    # rho >= tiny?
    movmskpd %xmm15, %r10
    test $1, %r10
    jnz .Lcs2_use_rho
    movsd %xmm14, %xmm3         # use tiny
.Lcs2_use_rho:
    movsd %xmm9, %xmm15
    mulsd %xmm13, %xmm15        # gamma * p
    divsd %xmm3, %xmm15         # / rho_eff
    sqrtsd %xmm15, %xmm3        # cs[i+1]
    
    # Find min sound speed
    movsd %xmm1, %xmm7
    movsd %xmm2, %xmm15
    cmpsd $1, %xmm15, %xmm7     # xmm7 < xmm15?
    andpd %xmm7, %xmm15
    andnpd %xmm7, %xmm2
    orpd %xmm15, %xmm2          # xmm2 = min(cs[i-1], cs[i])
    
    movsd %xmm2, %xmm7
    movsd %xmm3, %xmm15
    cmpsd $1, %xmm15, %xmm7     # xmm7 < xmm15?
    andpd %xmm7, %xmm15
    andnpd %xmm7, %xmm3
    orpd %xmm15, %xmm3          # xmm3 = min(cs[i], cs[i+1])
    
    # Calculate (u[i+1] - u[i-1]) / 2
    movsd %xmm6, %xmm7
    subsd %xmm4, %xmm7          # u[i+1] - u[i-1]
    mulsd .Lhalf(%rip), %xmm7   # / 2
    
    # Threshold 2: -0.1 * min_cs
    movsd %xmm3, %xmm15
    mulsd .Lneg_tenth(%rip), %xmm15     # -0.1 * min_cs
    
    # Condition 2: (u[i+1] - u[i-1])/2 <= -0.1 * min_cs
    cmpsd $2, %xmm7, %xmm15     # xmm15 <= xmm7?
    movmskpd %xmm15, %r10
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
