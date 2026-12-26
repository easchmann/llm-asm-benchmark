.section .rodata
.align 8
const_0_5: .double 0.5
const_neg_0_1: .double -0.1
const_zero: .double 0.0

.globl spark_shockdetect
.p2align 4
spark_shockdetect:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp        # Align stack to 16 bytes and save tiny
    
    # Save parameters
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13          # r13 = q
    movsd %xmm0, (%rsp)     # save tiny on stack at rsp
    mov %rdx, %r14          # r14 = shock
    
    xor %r15, %r15          # r15 = i (loop counter)
    
.loop_start:
    cmp %r15, %r12
    jle .end
    
    # Calculate offsets for cells i-1, i, i+1
    # Cell j is at q[7*(j+1)+v] where v is field index
    # So offset for cell j is 7*(j+1)*8 = 56*(j+1) bytes
    
    mov %r15, %rax
    add $1, %rax            # j = i-1, so j+1 = i
    imul $56, %rax          # 56 * i
    mov %rax, %r8           # r8 = offset to cell i-1
    
    mov %r15, %rax
    add $2, %rax            # j = i, so j+1 = i+1
    imul $56, %rax          # 56 * (i+1)
    mov %rax, %r9           # r9 = offset to cell i
    
    mov %r15, %rax
    add $3, %rax            # j = i+1, so j+1 = i+2
    imul $56, %rax          # 56 * (i+2)
    mov %rax, %r10          # r10 = offset to cell i+1
    
    # Load pressures (index 4): offset + 32
    movsd 32(%r13,%r8), %xmm1   # pressure[i-1]
    movsd 32(%r13,%r9), %xmm2   # pressure[i]
    movsd 32(%r13,%r10), %xmm3  # pressure[i+1]
    
    # Load velocities u (index 1): offset + 8
    movsd 8(%r13,%r8), %xmm4    # u[i-1]
    movsd 8(%r13,%r9), %xmm5    # u[i]
    movsd 8(%r13,%r10), %xmm6   # u[i+1]
    
    # Load densities (index 0): offset + 0
    movsd (%r13,%r8), %xmm7     # rho[i-1]
    movsd (%r13,%r9), %xmm8     # rho[i]
    movsd (%r13,%r10), %xmm9    # rho[i+1]
    
    # Load gamma (index 5): offset + 40
    movsd 40(%r13,%r8), %xmm10  # gamma[i-1]
    movsd 40(%r13,%r9), %xmm11  # gamma[i]
    movsd 40(%r13,%r10), %xmm12 # gamma[i+1]
    
    # Find minimum pressure
    movsd %xmm1, %xmm13    # min_p = p[i-1]
    comisd %xmm2, %xmm13
    jbe .skip_min_p1
    movsd %xmm2, %xmm13
.skip_min_p1:
    comisd %xmm3, %xmm13
    jbe .skip_min_p2
    movsd %xmm3, %xmm13
.skip_min_p2:
    
    # Calculate sound speeds and find minimum
    movsd (%rsp), %xmm0     # load tiny
    
    # Sound speed for i-1: sqrt(gamma[i-1] * p[i-1] / max(rho[i-1], tiny))
    movsd %xmm7, %xmm14
    comisd %xmm0, %xmm14
    jae .use_rho_im1
    movsd %xmm0, %xmm14
.use_rho_im1:
    movsd %xmm1, %xmm15
    mulsd %xmm10, %xmm15   # gamma[i-1] * p[i-1]
    divsd %xmm14, %xmm15   # / max(rho, tiny)
    sqrtsd %xmm15, %xmm15  # cs[i-1]
    
    # Sound speed for i: sqrt(gamma[i] * p[i] / max(rho[i], tiny))
    movsd %xmm8, %xmm14
    comisd %xmm0, %xmm14
    jae .use_rho_i
    movsd %xmm0, %xmm14
.use_rho_i:
    movsd %xmm2, %xmm7
    mulsd %xmm11, %xmm7    # gamma[i] * p[i]
    divsd %xmm14, %xmm7    # / max(rho, tiny)
    sqrtsd %xmm7, %xmm7    # cs[i]
    
    # Sound speed for i+1: sqrt(gamma[i+1] * p[i+1] / max(rho[i+1], tiny))
    movsd %xmm9, %xmm14
    comisd %xmm0, %xmm14
    jae .use_rho_ip1
    movsd %xmm0, %xmm14
.use_rho_ip1:
    movsd %xmm3, %xmm8
    mulsd %xmm12, %xmm8    # gamma[i+1] * p[i+1]
    divsd %xmm14, %xmm8    # / max(rho, tiny)
    sqrtsd %xmm8, %xmm8    # cs[i+1]
    
    # Find minimum sound speed
    movsd %xmm15, %xmm9    # min_cs = cs[i-1]
    comisd %xmm7, %xmm9
    jbe .skip_min_cs1
    movsd %xmm7, %xmm9
.skip_min_cs1:
    comisd %xmm8, %xmm9
    jbe .skip_min_cs2
    movsd %xmm8, %xmm9
.skip_min_cs2:
    
    # Condition 1: |p[i+1] - p[i-1]| >= min_p
    movsd %xmm3, %xmm0
    subsd %xmm1, %xmm0     # p[i+1] - p[i-1]
    
    # Get absolute value
    movsd const_zero(%rip), %xmm2
    comisd %xmm2, %xmm0
    jae .abs_done
    # negate: xmm0 = -xmm0
    movsd %xmm0, %xmm1
    xorpd %xmm0, %xmm0
    subsd %xmm1, %xmm0
.abs_done:
    
    comisd %xmm13, %xmm0
    jb .not_shock           # condition 1 failed
    
    # Condition 2: 0.5 * (u[i+1] - u[i-1]) <= -0.1 * min_cs
    movsd %xmm6, %xmm1
    subsd %xmm4, %xmm1     # u[i+1] - u[i-1]
    movsd const_0_5(%rip), %xmm2
    mulsd %xmm2, %xmm1     # 0.5 * (u[i+1] - u[i-1])
    
    movsd const_neg_0_1(%rip), %xmm2
    mulsd %xmm9, %xmm2     # -0.1 * min_cs
    
    comisd %xmm2, %xmm1
    ja .not_shock           # condition 2 failed
    
    # Both conditions hold: shock[i] = 1
    mov $1, %rax
    mov %rax, (%r14, %r15, 8)
    jmp .next_iter
    
.not_shock:
    mov $0, %rax
    mov %rax, (%r14, %r15, 8)
    
.next_iter:
    add $1, %r15
    jmp .loop_start
    
.end:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
