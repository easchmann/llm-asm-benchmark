.section .data
.align 8
c_0_5:       .double 0.5
c_2_0:       .double 2.0
c_minus_0_1: .double -0.1

.text
.globl spark_shockdetect
.type spark_shockdetect, @function
spark_shockdetect:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of cells)
    # rsi = q (pointer to primitive state array)
    # xmm0 = tiny (threshold for density)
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
    
    sub $64, %rsp
    movsd %xmm0, (%rsp)     # Save tiny on stack
    
    cmp $1, %r12
    jl .exit
    
    xor %r15, %r15          # i = 0 (loop counter)
    
.loop:
    cmp %r15, %r12
    jge .exit
    
    # Calculate byte offsets for cells
    # Cell index j is stored at q[7*(j+1) + v]
    # For cell i-1: 7*i offsets, at offset 56*i
    # For cell i: 7*(i+1) offsets, at offset 56*i + 56
    # For cell i+1: 7*(i+2) offsets, at offset 56*i + 112
    
    mov %r15, %rax
    imul $56, %rax          # rax = 56*i (56 = 7*8 bytes)
    
    mov %rax, %r8           # r8 = offset for cell i-1
    mov %rax, %r9
    add $56, %r9            # r9 = offset for cell i
    mov %rax, %r10
    add $112, %r10          # r10 = offset for cell i+1
    
    # Load pressures: variable index 4, offset = 4*8 = 32
    movsd 32(%r13, %r8), %xmm1     # p[i-1]
    movsd 32(%r13, %r9), %xmm2     # p[i]
    movsd 32(%r13, %r10), %xmm3    # p[i+1]
    
    # ===== CONDITION 1 =====
    # |p[i+1] - p[i-1]| / 2 >= 0.5 * min(p[i-1], p[i], p[i+1])
    
    movsd %xmm3, %xmm4
    subsd %xmm1, %xmm4      # diff = p[i+1] - p[i-1]
    
    # Get absolute value using x87 FPU
    sub $8, %rsp
    movsd %xmm4, (%rsp)
    fld (%rsp)
    fabs
    fstp (%rsp)
    movsd (%rsp), %xmm4
    add $8, %rsp
    
    # Divide by 2.0
    movsd c_2_0(%rip), %xmm5
    divsd %xmm5, %xmm4
    
    # Compute min pressure
    movsd %xmm1, %xmm6
    minsd %xmm2, %xmm6
    minsd %xmm3, %xmm6
    
    # Multiply by 0.5
    movsd c_0_5(%rip), %xmm5
    mulsd %xmm5, %xmm6
    
    # Check condition 1: xmm4 >= xmm6
    comisd %xmm6, %xmm4
    jb .no_shock
    
    # ===== CONDITION 2 =====
    # (u[i+1] - u[i-1]) / 2 <= -0.1 * min(c[i-1], c[i], c[i+1])
    
    # Load velocities: variable index 1, offset = 1*8 = 8
    movsd 8(%r13, %r8), %xmm4      # u[i-1]
    movsd 8(%r13, %r10), %xmm5     # u[i+1]
    
    # (u[i+1] - u[i-1]) / 2
    movsd %xmm5, %xmm6
    subsd %xmm4, %xmm6
    movsd c_0_5(%rip), %xmm5
    mulsd %xmm5, %xmm6
    
    # Load density and gamma for sound speed calculation
    # density: variable 0, offset 0
    # gamma: variable 5, offset = 5*8 = 40
    movsd 0(%r13, %r8), %xmm7      # rho[i-1]
    movsd 0(%r13, %r9), %xmm8      # rho[i]
    movsd 0(%r13, %r10), %xmm9     # rho[i+1]
    
    movsd 40(%r13, %r8), %xmm10    # gamma[i-1]
    movsd 40(%r13, %r9), %xmm11    # gamma[i]
    movsd 40(%r13, %r10), %xmm12   # gamma[i+1]
    
    movsd (%rsp), %xmm13           # tiny
    
    # Compute c[i-1] = sqrt(gamma[i-1] * p[i-1] / max(rho[i-1], tiny))
    movsd %xmm7, %xmm14
    maxsd %xmm13, %xmm14           # max(rho[i-1], tiny)
    movsd %xmm1, %xmm15
    mulsd %xmm10, %xmm15           # gamma[i-1] * p[i-1]
    divsd %xmm14, %xmm15
    
    sub $8, %rsp
    movsd %xmm15, (%rsp)
    fld (%rsp)
    fsqrt
    fstp (%rsp)
    movsd (%rsp), %xmm14
    add $8, %rsp
    
    # Compute c[i] = sqrt(gamma[i] * p[i] / max(rho[i], tiny))
    movsd %xmm8, %xmm15
    maxsd %xmm13, %xmm15
    movsd %xmm2, %xmm0
    mulsd %xmm11, %xmm0
    divsd %xmm15, %xmm0
    
    sub $8, %rsp
    movsd %xmm0, (%rsp)
    fld (%rsp)
    fsqrt
    fstp (%rsp)
    movsd (%rsp), %xmm15
    add $8, %rsp
    
    # Compute c[i+1] = sqrt(gamma[i+1] * p[i+1] / max(rho[i+1], tiny))
    movsd %xmm9, %xmm0
    maxsd %xmm13, %xmm0
    movsd %xmm3, %xmm4
    mulsd %xmm12, %xmm4
    divsd %xmm0, %xmm4
    
    sub $8, %rsp
    movsd %xmm4, (%rsp)
    fld (%rsp)
    fsqrt
    fstp (%rsp)
    movsd (%rsp), %xmm0
    add $8, %rsp
    
    # Find minimum sound speed
    minsd %xmm15, %xmm14
    minsd %xmm0, %xmm14
    
    # Multiply by -0.1
    movsd c_minus_0_1(%rip), %xmm5
    mulsd %xmm5, %xmm14
    
    # Check condition 2: xmm6 <= xmm14
    comisd %xmm14, %xmm6
    ja .no_shock
    
    # Both conditions satisfied: shock[i] = 1
    movq $1, (%r14, %r15, 8)
    jmp .next_iter
    
.no_shock:
    movq $0, (%r14, %r15, 8)
    
.next_iter:
    inc %r15
    jmp .loop
    
.exit:
    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
