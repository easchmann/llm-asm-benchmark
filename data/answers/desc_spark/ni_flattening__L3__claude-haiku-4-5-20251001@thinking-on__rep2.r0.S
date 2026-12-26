.section .text
.globl ni_flattening

ni_flattening:
    # rdi = n
    # rsi = q
    # rdx = flat
    
    xor %r8, %r8        # i = 0
    
.loop_i:
    cmp %r8, %rdi
    jge .done
    
    mov %r8, %rax
    imul $56, %rax      # 56*i (7 doubles per cell * 8 bytes)
    
    # Load pressures (P[i-2], P[i-1], P[i], P[i+1], P[i+2])
    movsd 32(%rsi, %rax), %xmm0       # P[i-2] = q[7*i+4]
    movsd 88(%rsi, %rax), %xmm1       # P[i-1] = q[7*i+11]
    movsd 144(%rsi, %rax), %xmm2      # P[i] = q[7*i+18]
    movsd 200(%rsi, %rax), %xmm3      # P[i+1] = q[7*i+25]
    movsd 256(%rsi, %rax), %xmm4      # P[i+2] = q[7*i+32]
    
    # d = |P[i+1] - P[i-1]|
    subsd %xmm1, %xmm3
    movsd %xmm3, %xmm5
    xorpd %xmm6, %xmm6
    subsd %xmm5, %xmm6
    maxsd %xmm6, %xmm5                # xmm5 = d
    
    # denom = max(|P[i+2] - P[i-2]|, 1e-99)
    subsd %xmm0, %xmm4
    movsd %xmm4, %xmm6
    xorpd %xmm7, %xmm7
    subsd %xmm6, %xmm7
    maxsd %xmm7, %xmm6
    movsd .one_e_99(%rip), %xmm7
    maxsd %xmm7, %xmm6
    
    # b = d / denom
    movsd %xmm5, %xmm0
    divsd %xmm6, %xmm0
    
    # z = d / (gamma[i] * P[i])
    movsd 152(%rsi, %rax), %xmm1      # gamma[i] = q[7*i+19]
    movsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3
    movsd %xmm5, %xmm4
    divsd %xmm3, %xmm4
    
    # Load velocities
    movsd 120(%rsi, %rax), %xmm1      # vx[i] = q[7*i+15]
    movsd 176(%rsi, %rax), %xmm3      # vx[i+1] = q[7*i+22]
    
    # Check if vx[i+1] < vx[i]
    comisd %xmm1, %xmm3
    jnb .velocity_not_decreasing
    
    # Velocity decreasing case
    movsd .const_0_85(%rip), %xmm2
    subsd %xmm0, %xmm2
    movsd .const_0_10(%rip), %xmm6
    divsd %xmm6, %xmm2
    
    # Clamp term1 to [0, 1]
    xorpd %xmm6, %xmm6
    maxsd %xmm6, %xmm2
    movsd .const_1_0(%rip), %xmm7
    minsd %xmm7, %xmm2
    
    # term2 = (0.75 - z) / 0.50, capped at 1
    movsd .const_0_75(%rip), %xmm3
    subsd %xmm4, %xmm3
    movsd .const_0_50(%rip), %xmm5
    divsd %xmm5, %xmm3
    minsd %xmm7, %xmm3
    
    # flat[i] = max(term1, term2), capped at 1
    maxsd %xmm3, %xmm2
    minsd %xmm7, %xmm2
    
    movsd %xmm2, %xmm0
    jmp .store_result
    
.velocity_not_decreasing:
    # flat[i] = 1.0
    movsd .const_1_0(%rip), %xmm0
    
.store_result:
    movsd %xmm0, (%rdx, %r8, 8)
    
    inc %r8
    jmp .loop_i
    
.done:
    ret

.section .rodata
.align 8
.const_0_85: .double 0.85
.const_0_10: .double 0.10
.const_0_75: .double 0.75
.const_0_50: .double 0.50
.const_1_0: .double 1.0
.one_e_99: .double 1e-99
