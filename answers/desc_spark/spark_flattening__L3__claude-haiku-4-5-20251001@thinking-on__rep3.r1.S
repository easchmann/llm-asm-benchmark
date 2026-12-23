.text
.globl spark_flattening
spark_flattening:
    xorl %ecx, %ecx  # i = 0
    
    # Load constants into xmm registers
    movsd .const_1e_minus_99(%rip), %xmm15
    movsd .const_0_85(%rip), %xmm14
    movsd .const_0_75(%rip), %xmm13
    movsd .const_0_25(%rip), %xmm12
    movsd .const_1_0(%rip), %xmm11
    movsd .const_0_1(%rip), %xmm10
    movsd .const_0_5(%rip), %xmm9
    xorpd %xmm8, %xmm8  # xmm8 = 0.0
    movapd .const_abs_mask(%rip), %xmm7
    
.loop_i:
    cmpl %edi, %ecx
    jge .end
    
    movsd %xmm11, %xmm6  # min_value = 1.0
    
    movl $-1, %r8d  # j_offset = -1
    
.loop_j:
    cmpl $2, %r8d
    jg .end_j
    
    movl %ecx, %eax
    addl %r8d, %eax  # j = i + j_offset
    
    # Calculate d = |pressure[j+1] - pressure[j-1]|
    
    movl %eax, %r9d
    incl %r9d  # r9d = j+1
    movl %r9d, %r10d
    imull $7, %r10d
    addl $25, %r10d
    movsd (%rsi,%r10,8), %xmm0
    
    movl %eax, %r9d
    decl %r9d  # r9d = j-1
    movl %r9d, %r10d
    imull $7, %r10d
    addl $25, %r10d
    movsd (%rsi,%r10,8), %xmm1
    
    subsd %xmm1, %xmm0
    andpd %xmm7, %xmm0  # Take absolute value
    
    # Calculate denominator = |pressure[j+2] - pressure[j-2]|
    
    movl %eax, %r9d
    addl $2, %r9d  # r9d = j+2
    movl %r9d, %r10d
    imull $7, %r10d
    addl $25, %r10d
    movsd (%rsi,%r10,8), %xmm2
    
    movl %eax, %r9d
    subl $2, %r9d  # r9d = j-2
    movl %r9d, %r10d
    imull $7, %r10d
    addl $25, %r10d
    movsd (%rsi,%r10,8), %xmm3
    
    subsd %xmm3, %xmm2
    andpd %xmm7, %xmm2  # Take absolute value
    
    # Ensure denominator >= 1e-99
    ucomisd %xmm15, %xmm2
    jae .denom_ok
    movsd %xmm15, %xmm2
.denom_ok:
    
    # beta = d / denominator
    movsd %xmm0, %xmm3
    divsd %xmm2, %xmm3
    
    # Calculate z = d / (gamma[j] * pressure[j])
    
    movl %eax, %r10d
    imull $7, %r10d
    addl $26, %r10d  # gamma[j]
    movsd (%rsi,%r10,8), %xmm4
    
    movl %eax, %r10d
    imull $7, %r10d
    addl $25, %r10d  # pressure[j]
    movsd (%rsi,%r10,8), %xmm5
    
    mulsd %xmm5, %xmm4  # gamma[j] * pressure[j]
    
    movsd %xmm0, %xmm5
    divsd %xmm4, %xmm5  # z
    
    # Load velocities
    
    movl %eax, %r9d
    incl %r9d  # r9d = j+1
    movl %r9d, %r10d
    imull $7, %r10d
    addl $22, %r10d  # x-velocity[j+1]
    movsd (%rsi,%r10,8), %xmm1
    
    movl %eax, %r9d
    decl %r9d  # r9d = j-1
    movl %r9d, %r10d
    imull $7, %r10d
    addl $22, %r10d  # x-velocity[j-1]
    movsd (%rsi,%r10,8), %xmm2
    
    # Compare: if velocity[j+1] < velocity[j-1]
    ucomisd %xmm2, %xmm1
    jae .else_case
    
    # If case: velocity[j+1] < velocity[j-1]
    
    # val1 = (0.85 - beta) / 0.1, clamped to [0, 1]
    movsd %xmm14, %xmm4
    subsd %xmm3, %xmm4
    divsd %xmm10, %xmm4
    
    maxsd %xmm8, %xmm4
    minsd %xmm11, %xmm4
    
    # val2 = (0.75 - z) / 0.5, capped at 1
    movsd %xmm13, %xmm1
    subsd %xmm5, %xmm1
    divsd %xmm9, %xmm1
    minsd %xmm11, %xmm1
    
    # value = max(val1, val2)
    maxsd %xmm1, %xmm4
    movsd %xmm4, %xmm1
    jmp .after_conditional
    
.else_case:
    movsd %xmm11, %xmm1  # value = 1.0
    
.after_conditional:
    # min_value = min(min_value, value)
    minsd %xmm1, %xmm6
    
    incl %r8d
    jmp .loop_j
    
.end_j:
    # Store min_value to flat[i]
    movsd %xmm6, (%rdx,%rcx,8)
    
    incl %ecx
    jmp .loop_i
    
.end:
    ret

.section .rodata
.align 16
.const_1e_minus_99:
    .double 1e-99
.const_0_85:
    .double 0.85
.const_0_75:
    .double 0.75
.const_0_25:
    .double 0.25
.const_1_0:
    .double 1.0
.const_0_1:
    .double 0.1
.const_0_5:
    .double 0.5
.const_abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
