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
    sub $8, %rsp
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
    
    # Load pressure from cells i-1, i, i+1
    mov %r8, %r9
    lea 0(%r13, %r9, 8), %rax   # offset = q + i*8
    
    movsd -56(%rax), %xmm1      # p[i-1] at offset 7*i*8 - 56 = 7*(i-1)*8 + 40*8
    
    # Actually let me recalculate: cell j has index 7*(j+1) in doubles
    # p is at offset 5 in each cell (5th double: density, vx, vy, vz, pressure)
    # So p[j] is at q[7*(j+1)+5]
    
    mov %r8, %r9
    
    # p[i-1]: q[7*i + 5]
    lea (%r13), %rax
    mov %r9, %rbx
    imul $7, %rbx
    movsd 40(%rax, %rbx, 8), %xmm1
    
    # p[i]: q[7*(i+1) + 5]
    mov %r9, %rbx
    add $1, %rbx
    imul $7, %rbx
    movsd 40(%rax, %rbx, 8), %xmm2
    
    # p[i+1]: q[7*(i+2) + 5]
    mov %r9, %rbx
    add $2, %rbx
    imul $7, %rbx
    movsd 40(%rax, %rbx, 8), %xmm3
    
    # Find min pressure
    movsd %xmm1, %xmm4
    cmpsd $1, %xmm2, %xmm4      # xmm4 = (p[i-1] < p[i]) ? -1 : 0
    movsd %xmm2, %xmm5
    andpd %xmm4, %xmm5          # xmm5 = p[i] if p[i] < p[i-1], else 0
    movsd %xmm1, %xmm6
    andnpd %xmm4, %xmm6         # xmm6 = p[i-1] if p[i] >= p[i-1], else 0
    orpd %xmm5, %xmm6           # xmm6 = min(p[i-1], p[i])
    
    movsd %xmm6, %xmm4
    cmpsd $1, %xmm3, %xmm4      # xmm4 = (min_so_far < p[i+1]) ? -1 : 0
    movsd %xmm3, %xmm5
    andpd %xmm4, %xmm5
    andnpd %xmm4, %xmm6
    orpd %xmm5, %xmm6           # xmm6 = min(p[i-1], p[i], p[i+1])
    
    movsd %xmm6, %xmm7          # xmm7 = min_pressure
    
    # Calculate |p[i+1] - p[i-1]| / 2
    movsd %xmm3, %xmm4
    subsd %xmm1, %xmm4
    # Take absolute value
    mov $0x7fffffffffffffff, %rax
    movq %rax, %xmm5
    andpd %xmm5, %xmm4
    movsd -8(%rbp), %xmm5       # load 0.5
    lea .Lhalf(%rip), %rax
    movsd (%rax), %xmm5
    mulsd %xmm5, %xmm4          # xmm4 = |p[i+1] - p[i-1]| / 2
    
    # Check condition 1: |p[i+1] - p[i-1]| / 2 >= 0.5 * min_pressure
    lea .Lhalf(%rip), %rax
    movsd (%rax), %xmm5
    mulsd %xmm7, %xmm5          # xmm5 = 0.5 * min_pressure
    
    cmpsd $2, %xmm4, %xmm5      # xmm5 = (0.5*min >= |p[i+1]-p[i-1]|/2) ? -1 : 0
    movmskpd %xmm5, %r10
    test %r10, %r10
    jz .Lno_shock
    
    # Load velocities
    mov %r9, %rbx
    imul $7, %rbx
    movsd 8(%r13, %rbx, 8), %xmm1      # u[i-1]
    
    mov %r9, %rbx
    add $1, %rbx
    imul $7, %rbx
    movsd 8(%r13, %rbx, 8), %xmm2      # u[i]
    
    mov %r9, %rbx
    add $2, %rbx
    imul $7, %rbx
    movsd 8(%r13, %rbx, 8), %xmm3      # u[i+1]
    
    # Load densities
    mov %r9, %rbx
    imul $7, %rbx
    movsd 0(%r13, %rbx, 8), %xmm4      # rho[i-1]
    
    mov %r9, %rbx
    add $1, %rbx
    imul $7, %rbx
    movsd 0(%r13, %rbx, 8), %xmm5      # rho[i]
    
    mov %r9, %rbx
    add $2, %rbx
    imul $7, %rbx
    movsd 0(%r13, %rbx, 8), %xmm6      # rho[i+1]
    
    # Load gammas
    mov %r9, %rbx
    imul $7, %rbx
    movsd 32(%r13, %rbx, 8), %xmm7     # gamma[i-1]
    
    mov %r9, %rbx
    add $1, %rbx
    imul $7, %rbx
    movsd 32(%r13, %rbx, 8), %xmm8     # gamma[i]
    
    mov %r9, %rbx
    add $2, %rbx
    imul $7, %rbx
    movsd 32(%r13, %rbx, 8), %xmm9     # gamma[i+1]
    
    # Load pressures again
    mov %r9, %rbx
    imul $7, %rbx
    movsd 40(%r13, %rbx, 8), %xmm10    # p[i-1]
    
    mov %r9, %rbx
    add $1, %rbx
    imul $7, %rbx
    movsd 40(%r13, %rbx, 8), %xmm11    # p[i]
    
    mov %r9, %rbx
    add $2, %rbx
    imul $7, %rbx
    movsd 40(%r13, %rbx, 8), %xmm12    # p[i+1]
    
    # Calculate sound speeds
    # cs[i-1] = sqrt(gamma[i-1] * p[i-1] / max(rho[i-1], tiny))
    lea -8(%rbp), %rax
    movsd (%rax), %xmm13        # tiny
    
    # For i-1
    movsd %xmm4, %xmm14         # rho[i-1]
    cmpsd $2, %xmm13, %xmm14    # rho < tiny?
    movsd %xmm13, %xmm15        # tiny
    andpd %xmm14, %xmm14        # clear if rho < tiny
    andnpd %xmm14, %xmm13       # select tiny if rho < tiny
    # This is complex. Let me use a simpler approach
    
    # max(rho[i-1], tiny)
    movsd %xmm4, %xmm14
    cmpsd $1, %xmm13, %xmm14    # rho < tiny?
    movsd %xmm13, %xmm15
    andpd %xmm14, %xmm15
    andnpd %xmm14, %xmm4
    orpd %xmm15, %xmm4
    # xmm4 now has max(rho[i-1], tiny)
    
    movsd %xmm7, %xmm14         # gamma[i-1]
    mulsd %xmm10, %xmm14        # gamma * p[i-1]
    divsd %xmm4, %xmm14         # / rho_eff
    sqrtsd %xmm14, %xmm14       # cs[i-1]
    movsd %xmm14, %xmm4         # xmm4 = cs[i-1]
    
    # For i
    movsd %xmm5, %xmm14         # rho[i]
    lea -8(%rbp), %rax
    movsd (%rax), %xmm13
    cmpsd $1, %xmm13, %xmm14
    movsd %xmm13, %xmm15
    andpd %xmm14, %xmm15
    andnpd %xmm14, %xmm5
    orpd %xmm15, %xmm5
    # xmm5 now has max(rho[i], tiny)
    
    movsd %xmm8, %xmm14         # gamma[i]
    mulsd %xmm11, %xmm14        # gamma * p[i]
    divsd %xmm5, %xmm14         # / rho_eff
    sqrtsd %xmm14, %xmm14       # cs[i]
    movsd %xmm14, %xmm5         # xmm5 = cs[i]
    
    # For i+1
    movsd %xmm6, %xmm14         # rho[i+1]
    lea -8(%rbp), %rax
    movsd (%rax), %xmm13
    cmpsd $1, %xmm13, %xmm14
    movsd %xmm13, %xmm15
    andpd %xmm14, %xmm15
    andnpd %xmm14, %xmm6
    orpd %xmm15, %xmm6
    # xmm6 now has max(rho[i+1], tiny)
    
    movsd %xmm9, %xmm14         # gamma[i+1]
    mulsd %xmm12, %xmm14        # gamma * p[i+1]
    divsd %xmm6, %xmm14         # / rho_eff
    sqrtsd %xmm14, %xmm14       # cs[i+1]
    movsd %xmm14, %xmm6         # xmm6 = cs[i+1]
    
    # Min sound speed
    movsd %xmm4, %xmm7
    cmpsd $1, %xmm5, %xmm7
    movsd %xmm5, %xmm14
    andpd %xmm7, %xmm14
    andnpd %xmm7, %xmm4
    orpd %xmm14, %xmm4
    
    movsd %xmm4, %xmm7
    cmpsd $1, %xmm6, %xmm7
    movsd %xmm6, %xmm14
    andpd %xmm7, %xmm14
    andnpd %xmm7, %xmm4
    orpd %xmm14, %xmm4          # xmm4 = min_cs
    
    # (u[i+1] - u[i-1]) / 2
    movsd %xmm3, %xmm7
    subsd %xmm1, %xmm7
    lea .Lhalf(%rip), %rax
    movsd (%rax), %xmm14
    mulsd %xmm14, %xmm7         # xmm7 = (u[i+1] - u[i-1]) / 2
    
    # -0.1 * min_cs
    lea .Lneg_tenth(%rip), %rax
    movsd (%rax), %xmm14
    mulsd %xmm4, %xmm14         # xmm14 = -0.1 * min_cs
    
    # Check condition 2: (u[i+1] - u[i-1])/2 <= -0.1*min_cs
    cmpsd $2, %xmm7, %xmm14     # (-0.1*cs <= (u[i+1]-u[i-1])/2)?
    movmskpd %xmm14, %r10
    test %r10, %r10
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
    add $8, %rsp
    pop %rbp
    ret

.section .rodata
.Lhalf:
    .double 0.5
.Lneg_tenth:
    .double -0.1
