.globl spark_shockdetect
spark_shockdetect:
    # Arguments (System V x86-64):
    # rdi = n (long)
    # rsi = q (const double *)
    # xmm0 = tiny (double)
    # rcx = shock (long *)
    
    push %rbp
    mov %rsp, %rbp
    sub $16, %rsp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12             # r12 = n
    mov %rsi, %r13             # r13 = q
    movsd %xmm0, -8(%rsp)      # Save tiny to stack
    mov %rcx, %r15             # r15 = shock
    
    cmp $1, %r12
    jl .Ldone
    
    xor %r8, %r8               # r8 = i (loop counter)
    
.Lloop:
    cmp %r8, %r12
    jge .Ldone
    
    # Calculate byte offsets for cells i-1, i, i+1
    # Cell j is at q[7*(j+1)] = offset 56*(j+1) bytes
    mov %r8, %r9
    add $1, %r9                # r9 = i+1
    imul $56, %r9, %r9         # r9 = byte offset for cell i (7*(i+1)*8)
    
    mov %r9, %r10
    sub $56, %r10              # r10 = offset for cell i-1
    mov %r9, %r11              # r11 = offset for cell i
    lea 56(%r9), %rax          # rax = offset for cell i+1
    
    # Load pressures (field 4 = offset 32 within cell)
    movsd 32(%r13,%r10), %xmm1 # p[i-1]
    movsd 32(%r13,%r11), %xmm2 # p[i]
    movsd 32(%r13,%rax), %xmm3 # p[i+1]
    
    # Find min pressure
    movsd %xmm1, %xmm4
    comisd %xmm2, %xmm4
    jbe .Lmin_p_skip1
    movsd %xmm2, %xmm4
.Lmin_p_skip1:
    comisd %xmm3, %xmm4
    jbe .Lmin_p_skip2
    movsd %xmm3, %xmm4
.Lmin_p_skip2:
    # xmm4 = min pressure
    
    # Condition 1: |p[i+1] - p[i-1]|/2 >= 0.5*min_p
    movsd %xmm3, %xmm5
    subsd %xmm1, %xmm5         # xmm5 = p[i+1] - p[i-1]
    
    # Absolute value
    movsd %xmm5, %xmm6
    xorpd %xmm7, %xmm7
    subsd %xmm6, %xmm7
    comisd %xmm6, %xmm7
    jbe .Labs_skip
    movsd %xmm7, %xmm6
.Labs_skip:
    # xmm6 = |p[i+1] - p[i-1]|
    
    # Divide by 2
    movsd .LC0(%rip), %xmm7    # 2.0
    divsd %xmm7, %xmm6         # xmm6 /= 2.0
    
    # Calculate 0.5 * min_p
    movsd .LC1(%rip), %xmm7    # 0.5
    mulsd %xmm4, %xmm7         # xmm7 = 0.5 * min_p
    
    # Check: |dp|/2 >= 0.5*min_p
    comisd %xmm7, %xmm6
    jb .Lno_shock              # If xmm6 < xmm7, not a shock
    
    # Condition 2: (u[i+1] - u[i-1])/2 <= -0.1 * min_cs
    # Load u_x (field 1 = offset 8 within cell)
    movsd 8(%r13,%r10), %xmm1  # u[i-1]
    movsd 8(%r13,%rax), %xmm2  # u[i+1]
    
    subsd %xmm1, %xmm2         # xmm2 = u[i+1] - u[i-1]
    divsd .LC0(%rip), %xmm2    # xmm2 /= 2.0
    
    # Calculate min sound speed
    # Sound speed = sqrt(gamma * p / max(rho, tiny))
    movsd -8(%rsp), %xmm8      # tiny
    
    # For cell i-1
    movsd 0(%r13,%r10), %xmm3  # rho[i-1]
    comisd %xmm8, %xmm3
    jae .Lcs_i1_skip
    movsd %xmm8, %xmm3
.Lcs_i1_skip:
    movsd 40(%r13,%r10), %xmm5 # gamma[i-1]
    movsd 32(%r13,%r10), %xmm6 # p[i-1]
    mulsd %xmm6, %xmm5         # gamma * p
    divsd %xmm3, %xmm5         # / rho
    sqrtsd %xmm5, %xmm5        # cs[i-1]
    
    # For cell i
    movsd 0(%r13,%r11), %xmm3  # rho[i]
    comisd %xmm8, %xmm3
    jae .Lcs_i_skip
    movsd %xmm8, %xmm3
.Lcs_i_skip:
    movsd 40(%r13,%r11), %xmm6 # gamma[i]
    movsd 32(%r13,%r11), %xmm7 # p[i]
    mulsd %xmm7, %xmm6         # gamma * p
    divsd %xmm3, %xmm6         # / rho
    sqrtsd %xmm6, %xmm6        # cs[i]
    
    # For cell i+1
    movsd 0(%r13,%rax), %xmm3  # rho[i+1]
    comisd %xmm8, %xmm3
    jae .Lcs_i2_skip
    movsd %xmm8, %xmm3
.Lcs_i2_skip:
    movsd 40(%r13,%rax), %xmm7 # gamma[i+1]
    movsd 32(%r13,%rax), %xmm9 # p[i+1]
    mulsd %xmm9, %xmm7         # gamma * p
    divsd %xmm3, %xmm7         # / rho
    sqrtsd %xmm7, %xmm7        # cs[i+1]
    
    # Find min cs
    movsd %xmm5, %xmm3
    comisd %xmm6, %xmm3
    jbe .Lmin_cs_skip1
    movsd %xmm6, %xmm3
.Lmin_cs_skip1:
    comisd %xmm7, %xmm3
    jbe .Lmin_cs_skip2
    movsd %xmm7, %xmm3
.Lmin_cs_skip2:
    # xmm3 = min cs
    
    # Check: du/2 <= -0.1 * min_cs
    movsd .LC2(%rip), %xmm4    # -0.1
    mulsd %xmm3, %xmm4         # -0.1 * min_cs
    
    comisd %xmm4, %xmm2        # Compare du/2 with -0.1*min_cs
    ja .Lno_shock              # If du/2 > threshold, not a shock
    
    # Both conditions met
    movq $1, (%r15,%r8,8)
    jmp .Lnext
    
.Lno_shock:
    movq $0, (%r15,%r8,8)
    
.Lnext:
    inc %r8
    jmp .Lloop
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
    leave
    ret

.section .rodata
.align 8
.LC0: .double 2.0
.LC1: .double 0.5
.LC2: .double -0.1
