.text
.globl spark_flattening
spark_flattening:
    xor ecx, ecx  # i = 0
    
    # Load constants
    movsd xmm15, [rip + .const_1e_minus_99]
    movsd xmm14, [rip + .const_0_85]
    movsd xmm13, [rip + .const_0_75]
    movsd xmm12, [rip + .const_0_25]
    movsd xmm11, [rip + .const_1_0]
    movsd xmm10, [rip + .const_0_1]
    movsd xmm9, [rip + .const_0_5]
    xorpd xmm8, xmm8  # xmm8 = 0.0
    movsd xmm7, [rip + .const_abs_mask]
    
.loop_i:
    cmp ecx, edi
    jge .end
    
    movsd xmm6, xmm11  # min_value = 1.0
    
    mov r8d, -1  # j_offset = -1
    
.loop_j:
    cmp r8d, 2
    jg .end_j
    
    mov eax, ecx
    add eax, r8d  # j = i + j_offset
    
    # Calculate d = |pressure[j+1] - pressure[j-1]|
    
    mov r9d, eax
    inc r9d  # j+1
    mov r10d, r9d
    imul r10d, 7
    add r10d, 25
    movsd xmm0, [rsi + r10*8]
    
    mov r9d, eax
    dec r9d  # j-1
    mov r10d, r9d
    imul r10d, 7
    add r10d, 25
    movsd xmm1, [rsi + r10*8]
    
    subsd xmm0, xmm1
    andpd xmm0, xmm7  # Take absolute value
    
    # Calculate denominator = |pressure[j+2] - pressure[j-2]|
    
    mov r9d, eax
    add r9d, 2  # j+2
    mov r10d, r9d
    imul r10d, 7
    add r10d, 25
    movsd xmm2, [rsi + r10*8]
    
    mov r9d, eax
    sub r9d, 2  # j-2
    mov r10d, r9d
    imul r10d, 7
    add r10d, 25
    movsd xmm3, [rsi + r10*8]
    
    subsd xmm2, xmm3
    andpd xmm2, xmm7  # Take absolute value
    
    # Ensure denominator >= 1e-99
    ucomisd xmm2, xmm15
    jae .denom_ok
    movsd xmm2, xmm15
.denom_ok:
    
    # beta = d / denominator
    movsd xmm3, xmm0
    divsd xmm3, xmm2
    
    # Calculate z = d / (gamma[j] * pressure[j])
    
    mov r10d, eax
    imul r10d, 7
    add r10d, 26  # gamma[j]
    movsd xmm4, [rsi + r10*8]
    
    mov r10d, eax
    imul r10d, 7
    add r10d, 25  # pressure[j]
    movsd xmm5, [rsi + r10*8]
    
    mulsd xmm4, xmm5  # gamma[j] * pressure[j]
    
    movsd xmm5, xmm0
    divsd xmm5, xmm4  # z
    
    # Load velocities
    
    mov r9d, eax
    inc r9d  # j+1
    mov r10d, r9d
    imul r10d, 7
    add r10d, 22  # velocity[j+1]
    movsd xmm1, [rsi + r10*8]
    
    mov r9d, eax
    dec r9d  # j-1
    mov r10d, r9d
    imul r10d, 7
    add r10d, 22  # velocity[j-1]
    movsd xmm2, [rsi + r10*8]
    
    # Compare: if velocity[j+1] < velocity[j-1]
    ucomisd xmm1, xmm2
    jae .else_case
    
    # If case: velocity[j+1] < velocity[j-1]
    
    # val1 = (0.85 - beta) / 0.1, clamped to [0, 1]
    movsd xmm4, xmm14
    subsd xmm4, xmm3
    divsd xmm4, xmm10
    
    maxsd xmm4, xmm8
    minsd xmm4, xmm11
    
    # val2 = (0.75 - z) / 0.5, capped at 1
    movsd xmm1, xmm13
    subsd xmm1, xmm5
    divsd xmm1, xmm9
    minsd xmm1, xmm11
    
    # value = max(val1, val2)
    maxsd xmm4, xmm1
    movsd xmm1, xmm4
    jmp .after_conditional
    
.else_case:
    movsd xmm1, xmm11  # value = 1.0
    
.after_conditional:
    # min_value = min(min_value, value)
    minsd xmm6, xmm1
    
    inc r8d
    jmp .loop_j
    
.end_j:
    # Store min_value to flat[i]
    movsd [rdx + rcx*8], xmm6
    
    inc ecx
    jmp .loop_i
    
.end:
    ret

.section .rodata
.align 8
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
