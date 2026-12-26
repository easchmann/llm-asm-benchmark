.section .data
.align 8
c_0_5:       .double 0.5
c_minus_0_1: .double -0.1

.text
.globl spark_shockdetect
.type spark_shockdetect, @function
spark_shockdetect:
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = q (pointer to primitive state array)
    # xmm0 = tiny
    # rcx = shock (output array pointer)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = q
    mov %rcx, %r14          # r14 = shock
    
    sub $16, %rsp
    movsd %xmm0, 8(%rsp)    # Save tiny at offset 8
    
    cmp $1, %r12
    jl .L_exit
    
    xor %r15, %r15          # r15 = i (loop counter)
    
.L_loop:
    cmp %r15, %r12
    jge .L_exit
    
    # Calculate byte offsets for cells
    # Cell i-1: q[7*i + v]       -> byte offset 56*i + 8*v
    # Cell i:   q[7*(i+1) + v]   -> byte offset 56*i + 56 + 8*v
    # Cell i+1: q[7*(i+2) + v]   -> byte offset 56*i + 112 + 8*v
    
    mov %r15, %rax
    imul $56, %rax          # rax = 56*i
    
    # Load pressures (v=4, byte offset = 32)
    movsd 32(%r13, %rax), %xmm1         # p[i-1]
    movsd 88(%r13, %rax), %xmm2         # p[i]
    movsd 144(%r13, %rax), %xmm3        # p[i+1]
    
    # ===== CONDITION 1 =====
    # |p[i+1] - p[i-1]| / 2 >= 0.5 * min(p[i-1], p[i], p[i+1])
    
    movsd %xmm3, %xmm4
    subsd %xmm1, %xmm4              # xmm4 = p[i+1] - p[i-1]
    
    # Get absolute value using FPU
    sub $8, %rsp
    movsd %xmm4, (%rsp)
    fld (%rsp)
    fabs
    fstp (%rsp)
    movsd (%rsp), %xmm4
    add $8, %rsp
    
    # Divide by 2.0
    movsd c_0_5(%rip), %xmm5
    mulsd %xmm5, %xmm4             # xmm4 = |p[i+1] - p[i-1]| / 2
    
    # Compute min pressure and multiply by 0.5
    movsd %xmm1, %xmm6
    minsd %xmm2, %xmm6
    minsd %xmm3, %xmm6
    mulsd %xmm5, %xmm6             # xmm6 = 0.5 * min(p)
    
    # Check condition 1: xmm4 >= xmm6
    comisd %xmm6, %xmm4
    jb .L_no_shock
    
    # ===== CONDITION 2 =====
    # (u[i+1] - u[i-1]) / 2 <= -0.1 * min(c[i-1], c[i], c[i+1])
    
    # Load velocities (v=1, byte offset = 8)
    movsd 8(%r13, %rax), %xmm7          # u[i-1]
    movsd 120(%r13, %rax), %xmm8        # u[i+1] = 8 + 112
    
    # (u[i+1] - u[i-1]) / 2
    movsd %xmm8, %xmm9
    subsd %xmm7, %xmm9                 # xmm9 = u[i+1] - u[i-1]
    mulsd %xmm5, %xmm9                 # xmm9 = (u[i+1] - u[i-1]) / 2
    
    # Load densities (v=0, offset=0) and gamma (v=5, offset=40)
    movsd 0(%r13, %rax), %xmm10         # rho[i-1]
    movsd 40(%r13, %rax), %xmm11        # gamma[i-1]
    movsd 56(%r13, %rax), %xmm12        # rho[i]
    movsd 96(%r13, %rax), %xmm13        # gamma[i]
    movsd 112(%r13, %rax), %xmm14       # rho[i+1]
    movsd 152(%r13, %rax), %xmm15       # gamma[i+1]
    
    movsd 8(%rsp), %xmm0                # tiny
    
    # Compute c[i-1] = sqrt(gamma[i-1] * p[i-1] / max(rho[i-1], tiny))
    maxsd %xmm0, %xmm10
    movsd %xmm1, %xmm1                  # p[i-1] (keep in xmm1)
    mulsd %xmm11, %xmm1                 # gamma[i-1] * p[i-1]
    divsd %xmm10, %xmm1                 # divide by max(rho, tiny)
    
    sub $8, %rsp
    movsd %xmm1, (%rsp)
    fld (%rsp)
    fsqrt
    fstp (%rsp)
    movsd (%rsp), %xmm10                # c[i-1]
    add $8, %rsp
    
    # Compute c[i] = sqrt(gamma[i] * p[i] / max(rho[i], tiny))
    maxsd %xmm0, %xmm12
    movsd %xmm2, %xmm2                  # p[i]
    mulsd %xmm13, %xmm2                 # gamma[i] * p[i]
    divsd %xmm12, %xmm2                 # divide by max(rho, tiny)
    
    sub $8, %rsp
    movsd %xmm2, (%rsp)
    fld (%rsp)
    fsqrt
    fstp (%rsp)
    movsd (%rsp), %xmm11                # c[i]
    add $8, %rsp
    
    # Compute c[i+1] = sqrt(gamma[i+1] * p[i+1] / max(rho[i+1], tiny))
    maxsd %xmm0, %xmm14
    movsd %xmm3, %xmm3                  # p[i+1]
    mulsd %xmm15, %xmm3                 # gamma[i+1] * p[i+1]
    divsd %xmm14, %xmm3                 # divide by max(rho, tiny)
    
    sub $8, %rsp
    movsd %xmm3, (%rsp)
    fld (%rsp)
    fsqrt
    fstp (%rsp)
    movsd (%rsp), %xmm12                # c[i+1]
    add $8, %rsp
    
    # Find minimum sound speed
    minsd %xmm11, %xmm10
    minsd %xmm12, %xmm10
    
    # Multiply by -0.1
    movsd c_minus_0_1(%rip), %xmm5
    mulsd %xmm5, %xmm10
    
    # Check condition 2: xmm9 <= xmm10
    comisd %xmm10, %xmm9
    ja .L_no_shock
    
    # Both conditions satisfied: shock[i] = 1
    movq $1, (%r14, %r15, 8)
    jmp .L_next_iter
    
.L_no_shock:
    movq $0, (%r14, %r15, 8)
    
.L_next_iter:
    inc %r15
    jmp .L_loop
    
.L_exit:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
