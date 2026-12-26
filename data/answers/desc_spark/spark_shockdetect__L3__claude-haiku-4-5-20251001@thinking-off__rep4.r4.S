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
    
    # Calculate cell offsets in bytes
    # Cell (i-1): offset = (7*((i-1)+1)+field)*8 = (7*i+field)*8
    # Cell i:    offset = (7*(i+1)+field)*8 = (7*(i+1)+field)*8
    # Cell (i+1): offset = (7*(i+2)+field)*8 = (7*(i+2)+field)*8
    
    mov %r8, %r9
    imul $7, %r9              # 7*i
    mov %r9, %r10             # r10 = 7*i (for cell i-1)
    add $7, %r9               # r9 = 7*(i+1) (for cell i)
    mov %r9, %r11
    add $7, %r11              # r11 = 7*(i+2) (for cell i+1)
    
    # Load pressures (field 4)
    movsd ((%rsi,%r10,8),8*4), %xmm1   # p[i-1]
    movsd ((%rsi,%r9,8),8*4), %xmm2    # p[i]
    movsd ((%rsi,%r11,8),8*4), %xmm3   # p[i+1]
    
    # Load velocities u (field 1)
    movsd ((%rsi,%r10,8),8*1), %xmm4   # u[i-1]
    movsd ((%rsi,%r9,8),8*1), %xmm5    # u[i]
    movsd ((%rsi,%r11,8),8*1), %xmm6   # u[i+1]
    
    # Load densities (field 0)
    movsd (%rsi,%r10,8), %xmm7         # rho[i-1]
    movsd (%rsi,%r9,8), %xmm8          # rho[i]
    movsd (%rsi,%r11,8), %xmm9         # rho[i+1]
    
    # Load gamma (field 5)
    movsd ((%rsi,%r10,8),8*5), %xmm10  # gamma[i-1]
    movsd ((%rsi,%r9,8),8*5), %xmm11   # gamma[i]
    movsd ((%rsi,%r11,8),8*5), %xmm12  # gamma[i+1]
    
    # Find minimum pressure
    movsd %xmm1, %xmm13
    comisd %xmm2, %xmm13
    jbe .min_p_skip1
    movsd %xmm2, %xmm13
.min_p_skip1:
    comisd %xmm3, %xmm13
    jbe .min_p_skip2
    movsd %xmm3, %xmm13
.min_p_skip2:
    
    # Calculate sound speeds
    movsd (%rsp), %xmm0       # load tiny
    
    # cs[i-1] = sqrt(gamma[i-1] * p[i-1] / max(rho[i-1], tiny))
    movsd %xmm7, %xmm14
    comisd %xmm0, %xmm14
    jae .rho_im1_ok
    movsd %xmm0, %xmm14
.rho_im1_ok:
    movsd %xmm1, %xmm15
    mulsd %xmm10, %xmm15
    divsd %xmm14, %xmm15
    sqrtsd %xmm15, %xmm15
    
    # cs[i] = sqrt(gamma[i] * p[i] / max(rho[i], tiny))
    movsd %xmm8, %xmm14
    comisd %xmm0, %xmm14
    jae .rho_i_ok
    movsd %xmm0, %xmm14
.rho_i_ok:
    movsd %xmm2, %xmm7
    mulsd %xmm11, %xmm7
    divsd %xmm14, %xmm7
    sqrtsd %xmm7, %xmm7
    
    # cs[i+1] = sqrt(gamma[i+1] * p[i+1] / max(rho[i+1], tiny))
    movsd %xmm9, %xmm14
    comisd %xmm0, %xmm14
    jae .rho_ip1_ok
    movsd %xmm0, %xmm14
.rho_ip1_ok:
    movsd %xmm3, %xmm8
    mulsd %xmm12, %xmm8
    divsd %xmm14, %xmm8
    sqrtsd %xmm8, %xmm8
    
    # Find minimum sound speed
    movsd %xmm15, %xmm9
    comisd %xmm7, %xmm9
    jbe .min_cs_skip1
    movsd %xmm7, %xmm9
.min_cs_skip1:
    comisd %xmm8, %xmm9
    jbe .min_cs_skip2
    movsd %xmm8, %xmm9
.min_cs_skip2:
    
    # Condition 1: |p[i+1] - p[i-1]| / 2 >= 0.5 * min_p
    # Which is: |p[i+1] - p[i-1]| >= min_p
    movsd %xmm3, %xmm0
    subsd %xmm1, %xmm0       # p[i+1] - p[i-1]
    
    # Get absolute value
    movapd %xmm0, %xmm1
    xorpd %xmm0, %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm1, %xmm2
    comisd %xmm0, %xmm2
    jae .abs_pos
    movsd %xmm0, %xmm2
.abs_pos:
    
    # Check: |p[i+1] - p[i-1]| / 2 >= 0.5 * min_p
    movsd const_0_5(%rip), %xmm0
    mulsd %xmm0, %xmm2       # |p[i+1] - p[i-1]| / 2
    mulsd %xmm0, %xmm13      # 0.5 * min_p
    comisd %xmm13, %xmm2
    jb .not_shock
    
    # Condition 2: 0.5 * (u[i+1] - u[i-1]) <= -0.1 * min_cs
    movsd %xmm6, %xmm0
    subsd %xmm4, %xmm0       # u[i+1] - u[i-1]
    movsd const_0_5(%rip), %xmm1
    mulsd %xmm1, %xmm0       # 0.5 * (u[i+1] - u[i-1])
    
    movsd const_neg_0_1(%rip), %xmm1
    mulsd %xmm9, %xmm1       # -0.1 * min_cs
    
    comisd %xmm1, %xmm0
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
