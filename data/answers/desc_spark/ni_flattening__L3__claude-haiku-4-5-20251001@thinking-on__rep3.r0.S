.text
.globl ni_flattening

ni_flattening:
    # rdi = n
    # rsi = q (pointer to array of doubles)
    # rdx = flat (pointer to output array of doubles)
    
    test rdi, rdi
    jle .done
    
    xor r8, r8          # r8 = i (loop counter)
    
.loop_i:
    cmp r8, rdi
    jge .done
    
    # Calculate byte offset: 56*i (7 doubles per cell * 8 bytes)
    mov rax, r8
    imul rax, 56
    
    # Load pressures for cells i-2, i-1, i, i+1, i+2
    # Cell j is stored at offset 7*(j+2), pressure at field 4
    movsd xmm0, [rsi + rax + 32]    # P[i-2] at 7*i+4
    movsd xmm1, [rsi + rax + 88]    # P[i-1] at 7*(i+1)+4
    movsd xmm2, [rsi + rax + 144]   # P[i]   at 7*(i+2)+4
    movsd xmm3, [rsi + rax + 200]   # P[i+1] at 7*(i+3)+4
    movsd xmm4, [rsi + rax + 256]   # P[i+2] at 7*(i+4)+4
    
    # Load velocities for cells i and i+1 (field 1)
    movsd xmm5, [rsi + rax + 120]   # vx[i]   at 7*(i+2)+1
    movsd xmm6, [rsi + rax + 176]   # vx[i+1] at 7*(i+3)+1
    
    # Load gamma for cell i (field 5)
    movsd xmm7, [rsi + rax + 152]   # gamma[i] at 7*(i+2)+5
    
    # Calculate d = |P[i+1] - P[i-1]|
    movsd xmm8, xmm3
    subsd xmm8, xmm1
    andpd xmm8, [rel abs_mask]
    
    # Calculate |P[i+2] - P[i-2]|
    movsd xmm9, xmm4
    subsd xmm9, xmm0
    andpd xmm9, [rel abs_mask]
    
    # Calculate b = d / max(|P[i+2] - P[i-2]|, 1e-99)
    movsd xmm10, [rel min_threshold]
    maxsd xmm9, xmm10
    movsd xmm11, xmm8
    divsd xmm11, xmm9
    
    # Calculate z = d / (gamma[i] * P[i])
    movsd xmm12, xmm7
    mulsd xmm12, xmm2
    movsd xmm13, xmm8
    divsd xmm13, xmm12
    
    # Check if vx[i+1] < vx[i]
    ucomisd xmm6, xmm5
    jae .else_case
    
    # Then case: vx[i+1] < vx[i]
    # First part: A = clamp((0.85 - b) / 0.10, 0, 1)
    movsd xmm0, [rel const_085]
    subsd xmm0, xmm11
    movsd xmm1, [rel const_01]
    divsd xmm0, xmm1
    
    movsd xmm1, [rel const_0]
    movsd xmm2, [rel const_1]
    maxsd xmm0, xmm1
    minsd xmm0, xmm2
    
    # Second part: B = min((0.75 - z) / 0.50, 1)
    movsd xmm1, [rel const_075]
    subsd xmm1, xmm13
    movsd xmm3, [rel const_050]
    divsd xmm1, xmm3
    minsd xmm1, xmm2
    
    # flat[i] = min(max(A, B), 1)
    maxsd xmm0, xmm1
    minsd xmm0, xmm2
    
    jmp .store_result
    
.else_case:
    # Else case: vx[i+1] >= vx[i], flat[i] = 1.0
    movsd xmm0, [rel const_1]
    
.store_result:
    movsd [rdx + r8*8], xmm0
    inc r8
    jmp .loop_i
    
.done:
    ret

.section .rodata
abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
const_0:
    .double 0.0
const_1:
    .double 1.0
const_085:
    .double 0.85
const_075:
    .double 0.75
const_01:
    .double 0.10
const_050:
    .double 0.50
min_threshold:
    .double 1e-99
