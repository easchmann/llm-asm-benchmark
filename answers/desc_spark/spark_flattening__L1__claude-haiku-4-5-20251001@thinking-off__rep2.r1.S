.globl spark_flattening
.text
.align 16
spark_flattening:
    # rdi = n
    # rsi = q
    # rdx = flat
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    # r12 = n
    # r13 = q
    # r14 = flat
    # r15 = current cell index (i)
    
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    
    # Create sign mask for absolute value (all bits set except sign bit)
    movsd .LC_one(%rip), %xmm15
    xorpd %xmm15, %xmm15
    subsd %xmm15, %xmm15         # xmm15 all zeros
    # Actually, let's just use a different approach - negate then maxsd with positive
    
    xor %r15, %r15              # i = 0
    
.L_outer_loop:
    cmp %r12, %r15
    jge .L_done
    
    movsd .LC_one(%rip), %xmm0     # m = 1.0
    
    # Inner loop: j = i-1, i, i+1
    mov $-1, %rbx               # j offset
    
.L_inner_loop:
    cmp $2, %rbx
    jgt .L_inner_done
    
    # Calculate cell index: actual_cell = i + j
    mov %r15, %rax
    add %rbx, %rax              # rax = i + j (absolute cell index for j)
    
    # d1 = |p[j+1] - p[j-1]|
    # p is at offset 4 (5th element: density, vx, vy, vz, pressure)
    mov %rax, %rcx
    add $1, %rcx                # j+1
    add $3, %rcx                # offset for guard cells
    imul $56, %rcx              # 7 doubles * 8 bytes
    movsd 32(%r13, %rcx), %xmm1  # p[j+1]
    
    mov %rax, %rcx
    sub $1, %rcx                # j-1
    add $3, %rcx
    imul $56, %rcx
    movsd 32(%r13, %rcx), %xmm2  # p[j-1]
    
    subsd %xmm2, %xmm1
    # Take absolute value
    movsd %xmm1, %xmm10
    xorpd %xmm11, %xmm11
    subsd %xmm10, %xmm11
    maxsd %xmm11, %xmm10        # xmm10 = |p[j+1] - p[j-1]| = d1
    
    # d2 = |p[j+2] - p[j-2]|
    mov %rax, %rcx
    add $2, %rcx                # j+2
    add $3, %rcx
    imul $56, %rcx
    movsd 32(%r13, %rcx), %xmm3  # p[j+2]
    
    mov %rax, %rcx
    sub $2, %rcx                # j-2
    add $3, %rcx
    imul $56, %rcx
    movsd 32(%r13, %rcx), %xmm4  # p[j-2]
    
    subsd %xmm4, %xmm3
    # Take absolute value
    movsd %xmm3, %xmm5
    xorpd %xmm11, %xmm11
    subsd %xmm5, %xmm11
    maxsd %xmm11, %xmm5         # xmm5 = |p[j+2] - p[j-2]| = d2
    
    # beta = d1 / max(d2, 1e-99)
    movsd .LC_1e_99(%rip), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm10, %xmm7
    divsd %xmm5, %xmm7          # xmm7 = beta
    
    # z = d1 / (gamma[j] * p[j])
    mov %rax, %rcx
    add $3, %rcx
    imul $56, %rcx
    movsd 40(%r13, %rcx), %xmm8  # gamma[j] (offset 5)
    movsd 32(%r13, %rcx), %xmm9  # p[j]
    mulsd %xmm8, %xmm9
    movsd %xmm10, %xmm8
    divsd %xmm9, %xmm8          # xmm8 = z
    
    # f = max(0, min(1, (0.85 - beta) / 0.1))
    movsd .LC_085(%rip), %xmm9
    subsd %xmm7, %xmm9
    movsd .LC_01(%rip), %xmm11
    divsd %xmm11, %xmm9
    movsd .LC_one(%rip), %xmm11
    minsd %xmm11, %xmm9
    xorpd %xmm11, %xmm11
    maxsd %xmm11, %xmm9         # xmm9 = f
    
    # Check u[j+1] < u[j-1]
    mov %rax, %rcx
    add $1, %rcx                # j+1
    add $3, %rcx
    imul $56, %rcx
    movsd 8(%r13, %rcx), %xmm2   # u[j+1] (offset 1)
    
    mov %rax, %rcx
    sub $1, %rcx                # j-1
    add $3, %rcx
    imul $56, %rcx
    movsd 8(%r13, %rcx), %xmm3   # u[j-1]
    
    ucomisd %xmm3, %xmm2
    jae .L_else_branch
    
    # if u[j+1] < u[j-1]:
    movsd .LC_075(%rip), %xmm11
    subsd %xmm8, %xmm11
    movsd .LC_05(%rip), %xmm4
    divsd %xmm4, %xmm11
    movsd .LC_one(%rip), %xmm4
    minsd %xmm4, %xmm11
    minsd %xmm11, %xmm9
    jmp .L_endif
    
.L_else_branch:
    # else: f = 1
    movsd .LC_one(%rip), %xmm9
    
.L_endif:
    # m = min(m, f)
    minsd %xmm9, %xmm0
    
    inc %rbx
    jmp .L_inner_loop
    
.L_inner_done:
    # Store m in flat[i]
    mov %r15, %rcx
    imul $8, %rcx
    movsd %xmm0, (%r14, %rcx)
    
    inc %r15
    jmp .L_outer_loop
    
.L_done:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.LC_one:    .double 1.0
.LC_1e_99:  .double 1e-99
.LC_085:    .double 0.85
.LC_075:    .double 0.75
.LC_025:    .double 0.25
.LC_01:     .double 0.1
.LC_05:     .double 0.5
