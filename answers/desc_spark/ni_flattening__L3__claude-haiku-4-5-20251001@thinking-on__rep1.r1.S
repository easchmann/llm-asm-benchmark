.globl ni_flattening

.section .rodata
.align 8
.const_1:    .double 1.0
.const_0_85: .double 0.85
.const_0_75: .double 0.75
.const_0_10: .double 0.10
.const_0_50: .double 0.50
.const_min:  .double 1e-99

.text
ni_flattening:
    # rdi = n, rsi = q, rdx = flat
    xor %r8, %r8        # i = 0
    
.loop:
    cmp %r8, %rdi
    jge .done
    
    # Compute q pointer for cell i
    # Each cell has 7 doubles, cell i starts at q[7*(i+2)]
    mov %r8, %rax
    add $2, %rax        # rax = i + 2
    imul $56, %rax      # rax = (i+2) * 56 bytes
    
    # Load pressures: p[i-2], p[i-1], p[i], p[i+1], p[i+2]
    movsd -112(%rsi, %rax), %xmm0   # p[i-2] at (i+2)*56 - 112 = i*56 + 112 - 112 = i*56
    movsd -56(%rsi, %rax), %xmm1    # p[i-1] at (i+2)*56 - 56 = i*56 + 56
    movsd 32(%rsi, %rax), %xmm2     # p[i] at (i+2)*56 + 32 = i*56 + 112 + 32 = i*56 + 144
    movsd 88(%rsi, %rax), %xmm3     # p[i+1] at (i+2)*56 + 88 = i*56 + 200
    movsd 144(%rsi, %rax), %xmm4    # p[i+2] at (i+2)*56 + 144 = i*56 + 256
    
    # Load gamma[i]
    movsd 40(%rsi, %rax), %xmm5     # gamma[i] at (i+2)*56 + 40 = i*56 + 152
    
    # Load x-velocities
    movsd 8(%rsi, %rax), %xmm6      # v[i] at (i+2)*56 + 8 = i*56 + 120
    movsd 64(%rsi, %rax), %xmm7     # v[i+1] at (i+2)*56 + 64 = i*56 + 176
    
    # Compute d = |p[i+1] - p[i-1]|
    movsd %xmm3, %xmm8
    subsd %xmm1, %xmm8
    movapd %xmm8, %xmm9
    xorpd %xmm14, %xmm14
    cmpltsd %xmm9, %xmm14           # Check if negative
    andpd %xmm14, %xmm8
    subsd %xmm8, %xmm9
    addsd %xmm8, %xmm9
    movsd %xmm9, %xmm8              # xmm8 = |p[i+1] - p[i-1]|
    
    # Simpler absolute value using branchless method
    movsd %xmm3, %xmm8
    subsd %xmm1, %xmm8              # xmm8 = p[i+1] - p[i-1]
    movsd %xmm8, %xmm9
    movsd %xmm4, %xmm10
    subsd %xmm0, %xmm10             # xmm10 = p[i+2] - p[i-2]
    movsd %xmm10, %xmm11
    
    # Use abs by clearing sign bit
    movsd .const_1(%rip), %xmm14
    movsd .const_min(%rip), %xmm12
    
    # Handle d = |p[i+1] - p[i-1]|
    xorpd %xmm14, %xmm14
    subsd %xmm8, %xmm14             # -xmm8
    maxsd %xmm8, %xmm14             # max(xmm8, -xmm8) = |xmm8|
    
    # Handle denominator for b
    xorpd %xmm15, %xmm15
    subsd %xmm10, %xmm15            # -xmm10
    maxsd %xmm10, %xmm15            # |xmm10|
    maxsd %xmm12, %xmm15            # max(|xmm10|, 1e-99)
    
    # b = d / max(|p[i+2]-p[i-2]|, 1e-99)
    movsd %xmm14, %xmm11
    divsd %xmm15, %xmm11
    
    # z = d / (gamma * p[i])
    movsd %xmm5, %xmm13
    mulsd %xmm2, %xmm13
    movsd %xmm14, %xmm12
    divsd %xmm13, %xmm12
    
    # Check if v[i+1] < v[i]
    comisd %xmm6, %xmm7
    jbe .flattening_off
    
    # v[i+1] < v[i]: compute flattening
    # x1 = clamp((0.85-b)/0.10, 0, 1)
    movsd .const_0_85(%rip), %xmm0
    subsd %xmm11, %xmm0
    divsd .const_0_10(%rip), %xmm0
    xorpd %xmm9, %xmm9
    maxsd %xmm9, %xmm0
    movsd .const_1(%rip), %xmm9
    minsd %xmm9, %xmm0
    
    # x2 = min((0.75-z)/0.50, 1)
    movsd .const_0_75(%rip), %xmm1
    subsd %xmm12, %xmm1
    divsd .const_0_50(%rip), %xmm1
    minsd %xmm9, %xmm1
    
    # flat[i] = min(max(x1,x2), 1)
    maxsd %xmm1, %xmm0
    minsd %xmm9, %xmm0
    
    movsd %xmm0, (%rdx, %r8, 8)
    jmp .next_iter
    
.flattening_off:
    # flat[i] = 1.0
    movsd .const_1(%rip), %xmm0
    movsd %xmm0, (%rdx, %r8, 8)
    
.next_iter:
    inc %r8
    jmp .loop
    
.done:
    ret
