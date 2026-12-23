.text
.globl ni_flattening

ni_flattening:
    # rdi = n
    # rsi = q (pointer to array of doubles)
    # rdx = flat (pointer to output array of doubles)
    
    testq %rdi, %rdi
    jle .done
    
    xorq %r8, %r8          # r8 = i (loop counter)
    
.loop_i:
    cmpq %rdi, %r8         # compare i and n
    jge .done              # if i >= n, jump to done
    
    # Calculate byte offset: 56*i (7 doubles per cell * 8 bytes)
    movq %r8, %rax
    imulq $56, %rax
    
    # Load pressures for cells i-2, i-1, i, i+1, i+2
    movsd 32(%rsi, %rax), %xmm0    # P[i-2]
    movsd 88(%rsi, %rax), %xmm1    # P[i-1]
    movsd 144(%rsi, %rax), %xmm2   # P[i]
    movsd 200(%rsi, %rax), %xmm3   # P[i+1]
    movsd 256(%rsi, %rax), %xmm4   # P[i+2]
    
    # Load velocities for cells i and i+1 (field 1)
    movsd 120(%rsi, %rax), %xmm5   # vx[i]
    movsd 176(%rsi, %rax), %xmm6   # vx[i+1]
    
    # Load gamma for cell i (field 5)
    movsd 152(%rsi, %rax), %xmm7   # gamma[i]
    
    # Calculate d = |P[i+1] - P[i-1]|
    movsd %xmm3, %xmm8
    subsd %xmm1, %xmm8
    andpd abs_mask(%rip), %xmm8
    
    # Calculate |P[i+2] - P[i-2]|
    movsd %xmm4, %xmm9
    subsd %xmm0, %xmm9
    andpd abs_mask(%rip), %xmm9
    
    # Calculate b = d / max(|P[i+2] - P[i-2]|, 1e-99)
    movsd min_threshold(%rip), %xmm10
    maxsd %xmm9, %xmm10
    movsd %xmm8, %xmm11
    divsd %xmm10, %xmm11
    
    # Calculate z = d / (gamma[i] * P[i])
    movsd %xmm7, %xmm12
    mulsd %xmm2, %xmm12
    movsd %xmm8, %xmm13
    divsd %xmm12, %xmm13
    
    # Check if vx[i+1] < vx[i]
    ucomisd %xmm5, %xmm6
    jae .else_case
    
    # Then case: vx[i+1] < vx[i]
    # First part: A = clamp((0.85 - b) / 0.10, 0, 1)
    movsd const_085(%rip), %xmm0
    subsd %xmm11, %xmm0
    movsd const_01(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    movsd const_0(%rip), %xmm1
    movsd const_1(%rip), %xmm2
    maxsd %xmm1, %xmm0
    minsd %xmm2, %xmm0
    
    # Second part: B = min((0.75 - z) / 0.50, 1)
    movsd const_075(%rip), %xmm1
    subsd %xmm13, %xmm1
    movsd const_050(%rip), %xmm3
    divsd %xmm3, %xmm1
    minsd %xmm2, %xmm1
    
    # flat[i] = min(max(A, B), 1)
    maxsd %xmm1, %xmm0
    minsd %xmm2, %xmm0
    
    jmp .store_result
    
.else_case:
    # Else case: vx[i+1] >= vx[i], flat[i] = 1.0
    movsd const_1(%rip), %xmm0
    
.store_result:
    movsd %xmm0, (%rdx, %r8, 8)
    incq %r8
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
