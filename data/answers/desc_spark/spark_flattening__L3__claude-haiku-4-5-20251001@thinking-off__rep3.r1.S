.globl spark_flattening
.text

spark_flattening:
    # rdi = n
    # rsi = q (pointer to primitive state array)
    # rdx = flat (pointer to output array)
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov $0, %r8          # i = 0 (current cell index)
    
.Lloop_i:
    cmp %rdi, %r8
    jge .Ldone_regs
    
    # flat[i] starts as 1.0
    movsd .Lone(%rip), %xmm0
    
    # Process j values: i-1, i, i+1
    mov $-1, %r9         # j_offset
    
.Lloop_j:
    cmp $2, %r9
    jg .Lstore_i
    
    # j = i + j_offset
    mov %r8, %r10
    add %r9, %r10
    
    # Calculate q indices: j-2, j-1, j, j+1, j+2 map to q indices j+1, j+2, j+3, j+4, j+5
    mov %r10, %r11
    add $1, %r11           # j-2+3 = j+1
    imul $56, %r11         # byte offset
    
    mov %r10, %r12
    add $2, %r12           # j-1+3 = j+2
    imul $56, %r12
    
    mov %r10, %r13
    add $3, %r13           # j+3
    imul $56, %r13
    
    mov %r10, %r14
    add $4, %r14           # j+1+3 = j+4
    imul $56, %r14
    
    mov %r10, %r15
    add $5, %r15           # j+2+3 = j+5
    imul $56, %r15
    
    # Load pressures (offset 32 = 4*8)
    movsd 32(%rsi,%r11), %xmm1   # p[j-2]
    movsd 32(%rsi,%r12), %xmm2   # p[j-1]
    movsd 32(%rsi,%r13), %xmm3   # p[j]
    movsd 32(%rsi,%r14), %xmm4   # p[j+1]
    movsd 32(%rsi,%r15), %xmm5   # p[j+2]
    
    # Load x-velocities (offset 8 = 1*8)
    movsd 8(%rsi,%r12), %xmm6    # vx[j-1]
    movsd 8(%rsi,%r14), %xmm7    # vx[j+1]
    
    # Load gamma (offset 40 = 5*8)
    movsd 40(%rsi,%r13), %xmm8   # gamma[j]
    
    # d = |p[j+1] - p[j-1]|
    movsd %xmm4, %xmm9
    subsd %xmm2, %xmm9
    andpd .Labsmask(%rip), %xmm9  # xmm9 = d
    
    # denominator for beta = |p[j+2] - p[j-2]|
    movsd %xmm5, %xmm10
    subsd %xmm1, %xmm10
    andpd .Labsmask(%rip), %xmm10
    
    # beta = d / max(denom, 1e-99)
    movsd .Lmin_denom(%rip), %xmm11
    maxsd %xmm11, %xmm10
    movsd %xmm9, %xmm11
    divsd %xmm10, %xmm11          # xmm11 = beta
    
    # z = d / (gamma * p[j])
    movsd %xmm3, %xmm10
    mulsd %xmm8, %xmm10           # gamma * p[j]
    movsd %xmm9, %xmm12
    divsd %xmm10, %xmm12          # xmm12 = z
    
    # Check if vx[j+1] < vx[j-1]
    ucomisd %xmm6, %xmm7
    jae .Lno_decrease
    
    # Velocity decreases: compute (0.85 - beta) / 0.1, clamped to [0,1]
    movsd .L0_85(%rip), %xmm10
    subsd %xmm11, %xmm10
    movsd .L0_1(%rip), %xmm13
    divsd %xmm13, %xmm10
    
    # Clamp to [0, 1]
    xorpd %xmm13, %xmm13
    maxsd %xmm13, %xmm10
    movsd .Lone(%rip), %xmm13
    minsd %xmm13, %xmm10          # xmm10 = first value
    
    # Compute (0.75 - z) / 0.5, capped at 1
    movsd .L0_75(%rip), %xmm13
    subsd %xmm12, %xmm13
    movsd .L0_5(%rip), %xmm14
    divsd %xmm14, %xmm13
    
    movsd .Lone(%rip), %xmm14
    minsd %xmm14, %xmm13          # xmm13 = second value (capped at 1)
    
    # value = max(first, second)
    maxsd %xmm13, %xmm10
    jmp .Lupdate_min
    
.Lno_decrease:
    # value = 1.0
    movsd .Lone(%rip), %xmm10
    
.Lupdate_min:
    # flat[i] = min(flat[i], value)
    minsd %xmm10, %xmm0
    
    add $1, %r9
    jmp .Lloop_j
    
.Lstore_i:
    # Store flat[i]
    mov %r8, %rax
    imul $8, %rax
    movsd %xmm0, (%rdx,%rax)
    
    add $1, %r8
    jmp .Lloop_i
    
.Ldone_regs:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.section .rodata
.Lone:           .double 1.0
.L0_85:          .double 0.85
.L0_75:          .double 0.75
.L0_5:           .double 0.5
.L0_1:           .double 0.1
.Lmin_denom:     .double 1e-99
.Labsmask:       .quad 0x7fffffffffffffff
                 .quad 0x0
