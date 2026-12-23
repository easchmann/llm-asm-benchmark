.globl ni_flattening

.section .rodata
.align 16
.abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF

.align 8
.const_1:    .double 1.0
.const_0_85: .double 0.85
.const_0_75: .double 0.75
.const_0_10: .double 0.10
.const_0_50: .double 0.50
.min_val:    .double 1e-99

.text
ni_flattening:
    # rdi = n
    # rsi = q (pointer to double array)
    # rdx = flat (pointer to output array)
    
    xor %r8, %r8        # r8 = i (loop counter)
    
.loop:
    cmp %r8, %rdi
    jge .done
    
    # Calculate q + 56*i (base offset for cell i access)
    mov %r8, %rax
    imul $56, %rax      # rax = 56*i
    
    # Load pressures from cells i-2, i-1, i, i+1, i+2
    # Cell i-2: q[7*i + 4] at byte offset 56*i + 32
    movsd 32(%rsi, %rax, 1), %xmm0
    # Cell i-1: q[7*i + 11] at byte offset 56*i + 88
    movsd 88(%rsi, %rax, 1), %xmm1
    # Cell i: q[7*i + 18] at byte offset 56*i + 144
    movsd 144(%rsi, %rax, 1), %xmm2
    # Cell i+1: q[7*i + 25] at byte offset 56*i + 200
    movsd 200(%rsi, %rax, 1), %xmm3
    # Cell i+2: q[7*i + 32] at byte offset 56*i + 256
    movsd 256(%rsi, %rax, 1), %xmm4
    
    # Load gamma[i]: q[7*i + 19] at byte offset 56*i + 152
    movsd 152(%rsi, %rax, 1), %xmm5
    
    # Load x-velocities
    # v[i]: q[7*i + 15] at byte offset 56*i + 120
    movsd 120(%rsi, %rax, 1), %xmm6
    # v[i+1]: q[7*i + 22] at byte offset 56*i + 176
    movsd 176(%rsi, %rax, 1), %xmm7
    
    # Calculate d = |p[i+1] - p[i-1]|
    movsd %xmm3, %xmm8
    subsd %xmm1, %xmm8         # xmm8 = p[i+1] - p[i-1]
    movapd .abs_mask(%rip), %xmm14
    andpd %xmm14, %xmm8        # xmm8 = |p[i+1] - p[i-1]|
    
    # Calculate |p[i+2] - p[i-2]| and ensure it's at least 1e-99
    movsd %xmm4, %xmm9
    subsd %xmm0, %xmm9         # xmm9 = p[i+2] - p[i-2]
    andpd %xmm14, %xmm9        # xmm9 = |p[i+2] - p[i-2]|
    movsd .min_val(%rip), %xmm10
    maxsd %xmm10, %xmm9        # xmm9 = max(|p[i+2] - p[i-2]|, 1e-99)
    
    # Calculate b = d / max(|p[i+2] - p[i-2]|, 1e-99)
    movsd %xmm8, %xmm11
    divsd %xmm9, %xmm11        # xmm11 = b
    
    # Calculate z = d / (gamma * p[i])
    movsd %xmm5, %xmm12
    mulsd %xmm2, %xmm12        # xmm12 = gamma * p[i]
    movsd %xmm8, %xmm13
    divsd %xmm12, %xmm13       # xmm13 = z
    
    # Check if v[i+1] < v[i]
    comisd %xmm6, %xmm7
    jae .no_flattening          # if v[i+1] >= v[i], jump to no_flattening
    
    # v[i+1] < v[i]: compute flattening coefficient
    # x1 = clamp((0.85 - b) / 0.10, 0, 1)
    movsd .const_0_85(%rip), %xmm10
    subsd %xmm11, %xmm10       # xmm10 = 0.85 - b
    movsd .const_0_10(%rip), %xmm12
    divsd %xmm12, %xmm10       # xmm10 = (0.85 - b) / 0.10
    
    # Clamp x1 to [0, 1]
    xorpd %xmm14, %xmm14       # xmm14 = 0.0
    maxsd %xmm14, %xmm10       # max with 0
    movsd .const_1(%rip), %xmm14
    minsd %xmm14, %xmm10       # min with 1, xmm10 = x1
    
    # x2 = min((0.75 - z) / 0.50, 1)
    movsd .const_0_75(%rip), %xmm12
    subsd %xmm13, %xmm12       # xmm12 = 0.75 - z
    movsd .const_0_50(%rip), %xmm14
    divsd %xmm14, %xmm12       # xmm12 = (0.75 - z) / 0.50
    
    movsd .const_1(%rip), %xmm14
    minsd %xmm14, %xmm12       # xmm12 = min((0.75 - z) / 0.50, 1) = x2
    
    # flat[i] = max(x1, x2)
    maxsd %xmm12, %xmm10
    
    # Cap at 1
    movsd .const_1(%rip), %xmm14
    minsd %xmm14, %xmm10
    
    # Store result
    movsd %xmm10, (%rdx, %r8, 8)
    
    jmp .next_iter
    
.no_flattening:
    # flat[i] = 1
    movsd .const_1(%rip), %xmm10
    movsd %xmm10, (%rdx, %r8, 8)
    
.next_iter:
    inc %r8
    jmp .loop
    
.done:
    ret
