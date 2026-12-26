.section .rodata
.align 8
const_0_5: .double 0.5
const_neg_0_1: .double -0.1

.globl spark_shockdetect
.p2align 4
spark_shockdetect:
    push %rbp
    mov %rsp, %rbp
    sub $8, %rsp              # Space for tiny
    
    # rdi = n, rsi = q, xmm0 = tiny, rdx = shock
    movsd %xmm0, (%rsp)       # save tiny on stack
    
    xor %r8, %r8              # r8 = i (loop counter)
    
.loop_start:
    cmp %r8, %rdi
    jle .end
    
    # Calculate cell offsets
    # Cell (i-1): base_idx = 7*i, q_offset = base_idx * 8
    # Cell i:    base_idx = 7*(i+1), q_offset = base_idx * 8
    # Cell (i+1): base_idx = 7*(i+2), q_offset = base_idx * 8
    
    mov %r8, %r9
    imul $56, %r9             # 7*i*8 (for cell i-1)
    mov %r9, %r10             # r10 = 7*i*8
    add $56, %r9              # r9 = 7*(i+1)*8 (for cell i)
    mov %r9, %r11
    add $56, %r11             # r11 = 7*(i+2)*8 (for cell i+1)
    
    # Load pressures (field 4, offset 32 bytes from cell base)
    movsd 32(%rsi,%r10,1), %xmm1      # p[i-1]
    movsd 32(%rsi,%r9,1), %xmm2       # p[i]
    movsd 32(%rsi,%r11,1), %xmm3      # p[i+1]
    
    # Load velocities u (field 1, offset 8 bytes from cell base)
    movsd 8(%rsi,%r10,1), %xmm4       # u[i-1]
    movsd 8(%rsi,%r9,1), %xmm5        # u[i]
    movsd 8(%rsi,%r11,1), %xmm6       # u[i+1]
    
    # Load densities (field 0, offset 0 bytes from cell base)
    movsd 0(%rsi,%r10,1), %xmm7       # rho[i-1]
    movsd 0(%rsi,%r9,1), %xmm8        # rho[i]
    movsd 0(%rsi,%r11,1), %xmm10      # rho[i+1]
    
    # Load gamma (field 5, offset 40 bytes from cell base)
    movsd 40(%rsi,%r10,1), %xmm11     # gamma[i-1]
    movsd 40(%rsi,%r9,1), %xmm12      # gamma[i]
    movsd 40(%rsi,%r11,1), %xmm13     # gamma[i+1]
    
    # Find minimum pressure
    movsd %xmm1, %xmm14
    comisd %xmm2, %xmm14
    jbe .min_p_skip1
    movsd %xmm2, %xmm14
.min_p_skip1:
    comisd %xmm3, %xmm14
    jbe .min_p_skip2
    movsd %xmm3, %xmm14
.min_p_skip2:
    # xmm14 now contains min_p
    
    # Load tiny
    movsd (%rsp), %xmm0       # load tiny
    
    # Calculate sound speeds
    # cs[i-1] = sqrt(gamma[i-1] * p[i-1] / max(rho[i-1], tiny))
    movsd %xmm7, %xmm15
    comisd %xmm0, %xmm15
    jae .rho_im1_ok
    movsd %xmm0, %xmm15
.rho_im1_ok:
    movsd %xmm1, %xmm1
    mulsd %xmm11, %xmm1
    divsd %xmm15, %xmm1
    sqrtsd %xmm1, %xmm1
    
    # cs[i] = sqrt(gamma[i] * p[i] / max(rho[i], tiny))
    movsd %xmm8, %xmm15
    comisd %xmm0, %xmm15
    jae .rho_i_ok
    movsd %xmm0, %xmm15
.rho_i_ok:
    movsd %xmm2, %xmm2
    mulsd %xmm12, %xmm2
    divsd %xmm15, %xmm2
    sqrtsd %xmm2, %xmm2
    
    # cs[i+1] = sqrt(gamma[i+1] * p[i+1] / max(rho[i+1], tiny))
    movsd %xmm10, %xmm15
    comisd %xmm0, %xmm15
    jae .rho_ip1_ok
    movsd %xmm0, %xmm15
.rho_ip1_ok:
    movsd %xmm3, %xmm3
    mulsd %xmm13, %xmm3
    divsd %xmm15, %xmm3
    sqrtsd %xmm3, %xmm3
    
    # Find minimum sound speed (cs stored in xmm1, xmm2, xmm3)
    movsd %xmm1, %xmm15
    comisd %xmm2, %xmm15
    jbe .min_cs_skip1
    movsd %xmm2, %xmm15
.min_cs_skip1:
    comisd %xmm3, %xmm15
    jbe .min_cs_skip2
    movsd %xmm3, %xmm15
.min_cs_skip2:
    # xmm15 now contains min_cs
    
    # Condition 1: |p[i+1] - p[i-1]| / 2 >= 0.5 * min_p
    movsd %xmm3, %xmm1       # Reload p[i+1]
    movsd 32(%rsi,%r11,1), %xmm1
    movsd 32(%rsi,%r10,1), %xmm4
    subsd %xmm4, %xmm1       # p[i+1] - p[i-1]
    
    # Get absolute value
    movapd %xmm1, %xmm4
    xorpd %xmm5, %xmm5
    subsd %xmm4, %xmm5
    maxsd %xmm4, %xmm5
    movsd %xmm5, %xmm1       # |p[i+1] - p[i-1]|
    
    # Check: |p[i+1] - p[i-1]| / 2 >= 0.5 * min_p
    movsd const_0_5(%rip), %xmm4
    movsd %xmm1, %xmm5
    mulsd %xmm4, %xmm5       # |p[i+1] - p[i-1]| / 2
    movsd %xmm14, %xmm1
    mulsd %xmm4, %xmm1       # 0.5 * min_p
    comisd %xmm1, %xmm5
    jb .not_shock
    
    # Condition 2: 0.5 * (u[i+1] - u[i-1]) <= -0.1 * min_cs
    movsd 8(%rsi,%r11,1), %xmm4       # u[i+1]
    movsd 8(%rsi,%r10,1), %xmm5       # u[i-1]
    subsd %xmm5, %xmm4       # u[i+1] - u[i-1]
    movsd const_0_5(%rip), %xmm5
    mulsd %xmm5, %xmm4       # 0.5 * (u[i+1] - u[i-1])
    
    movsd const_neg_0_1(%rip), %xmm5
    mulsd %xmm15, %xmm5      # -0.1 * min_cs
    
    comisd %xmm5, %xmm4
    ja .not_shock
    
    # Both conditions hold: shock[i] = 1
    mov $1, (%rdx,%r8,8)
    jmp .next_iter
    
.not_shock:
    mov $0, (%rdx,%r8,8)
    
.next_iter:
    add $1, %r8
    jmp .loop_start
    
.end:
    add $8, %rsp
    pop %rbp
    ret
