.globl spark_shockdetect
spark_shockdetect:
    test %rdi, %rdi
    jle return_label
    
    xor %r8, %r8
    
loop_label:
    cmp %r8, %rdi
    jge return_label
    
    mov %r8, %r9
    imul $56, %r9
    
    # Load pressures
    movsd 32(%rsi, %r9), %xmm1
    movsd 88(%rsi, %r9), %xmm2
    movsd 144(%rsi, %r9), %xmm3
    
    # Find min pressure
    movsd %xmm1, %xmm4
    minsd %xmm2, %xmm4
    minsd %xmm3, %xmm4
    
    # Condition 1: |p(i+1) - p(i-1)| >= min_p
    movsd %xmm3, %xmm5
    subsd %xmm1, %xmm5
    
    # Compute absolute value: max(x, -x)
    xorpd %xmm6, %xmm6
    subsd %xmm5, %xmm6
    maxsd %xmm5, %xmm6
    
    comisd %xmm4, %xmm6
    jb not_shock
    
    # Load velocities
    movsd 8(%rsi, %r9), %xmm1
    movsd 120(%rsi, %r9), %xmm2
    subsd %xmm1, %xmm2
    
    # Calculate sound speed for cell i-1
    movsd (%rsi, %r9), %xmm1
    maxsd %xmm0, %xmm1
    movsd 32(%rsi, %r9), %xmm3
    divsd %xmm1, %xmm3
    movsd 40(%rsi, %r9), %xmm4
    mulsd %xmm4, %xmm3
    sqrtsd %xmm3, %xmm3
    
    # Calculate sound speed for cell i
    movsd 56(%rsi, %r9), %xmm1
    maxsd %xmm0, %xmm1
    movsd 88(%rsi, %r9), %xmm4
    divsd %xmm1, %xmm4
    movsd 96(%rsi, %r9), %xmm5
    mulsd %xmm5, %xmm4
    sqrtsd %xmm4, %xmm4
    
    # Calculate sound speed for cell i+1
    movsd 112(%rsi, %r9), %xmm1
    maxsd %xmm0, %xmm1
    movsd 144(%rsi, %r9), %xmm5
    divsd %xmm1, %xmm5
    movsd 152(%rsi, %r9), %xmm6
    mulsd %xmm6, %xmm5
    sqrtsd %xmm5, %xmm5
    
    # Find min sound speed
    minsd %xmm4, %xmm3
    minsd %xmm5, %xmm3
    
    # Condition 2: u(i+1) - u(i-1) <= -0.2 * min_c
    movsd .const_neg_0_2(%rip), %xmm1
    mulsd %xmm3, %xmm1
    
    comisd %xmm1, %xmm2
    ja not_shock
    
    # Both conditions pass: shock[i] = 1
    movq $1, (%rdx, %r8, 8)
    jmp next_iter
    
not_shock:
    # Condition failed: shock[i] = 0
    movq $0, (%rdx, %r8, 8)
    
next_iter:
    inc %r8
    jmp loop_label
    
return_label:
    ret

.section .rodata
.align 8
.const_neg_0_2:
    .double -0.2
