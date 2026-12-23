.globl spark_flattening
.p2align 4
spark_flattening:
    # rdi = n
    # rsi = q
    # rdx = flat
    
    # Check n >= 1
    cmp $1, %rdi
    jl .Ldone
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    # r12 = n
    # r13 = q
    # r14 = flat
    # r15 = loop counter (i)
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    xor %r15, %r15
    
.Louter_loop:
    cmp %r15, %r12
    jle .Ldone_restore
    
    # m = 1.0 initially
    movsd .Lone(%rip), %xmm0
    
    # Inner loop over j = i-1, i, i+1
    xor %r8, %r8            # r8 = iteration counter (0, 1, 2)
    
.Linner_loop:
    # j ranges from i-1 to i+1 (3 iterations)
    cmp $3, %r8
    jge .Linner_done
    
    # Calculate j value: j = i - 1 + iteration
    mov %r15, %rax
    add %r8, %rax
    sub $1, %rax            # rax = j
    
    # Load pressure values p[j-1], p[j], p[j+1], p[j-2], p[j+2]
    # For cell at index j, base offset is 7*(j+3)
    # Pressure is element 4 within cell
    
    # p[j]
    mov %rax, %rcx
    add $3, %rcx
    imul $7, %rcx
    add $4, %rcx
    movsd (%r13, %rcx, 8), %xmm2
    
    # p[j-1]
    mov %rax, %rcx
    add $2, %rcx
    imul $7, %rcx
    add $4, %rcx
    movsd (%r13, %rcx, 8), %xmm1
    
    # p[j+1]
    mov %rax, %rcx
    add $4, %rcx
    imul $7, %rcx
    add $4, %rcx
    movsd (%r13, %rcx, 8), %xmm3
    
    # p[j-2]
    mov %rax, %rcx
    add $1, %rcx
    imul $7, %rcx
    add $4, %rcx
    movsd (%r13, %rcx, 8), %xmm4
    
    # p[j+2]
    mov %rax, %rcx
    add $5, %rcx
    imul $7, %rcx
    add $4, %rcx
    movsd (%r13, %rcx, 8), %xmm5
    
    # d1 = |p[j+1] - p[j-1]|
    movsd %xmm3, %xmm6
    subsd %xmm1, %xmm6
    movsd %xmm6, %xmm11
    xorpd %xmm11, %xmm11
    subsd %xmm6, %xmm11    # Get absolute value by negating if needed
    movsd %xmm6, %xmm7
    comisd %xmm11, %xmm7
    cmovbe %xmm11, %xmm6   # d1 in xmm6 (absolute value)
    
    # Simpler approach for absolute value
    movsd %xmm3, %xmm6
    subsd %xmm1, %xmm6
    movsd %xmm6, %xmm11
    andpd .Lmask_abs(%rip), %xmm11
    movsd %xmm11, %xmm6    # d1 in xmm6
    
    # d2 = |p[j+2] - p[j-2]|
    movsd %xmm5, %xmm7
    subsd %xmm4, %xmm7
    andpd .Lmask_abs(%rip), %xmm7  # d2 in xmm7
    
    # beta = d1 / max(d2, 1e-99)
    movsd .Lmin_d2(%rip), %xmm8
    maxsd %xmm7, %xmm8
    movsd %xmm6, %xmm14    # save d1
    movsd %xmm6, %xmm9
    divsd %xmm8, %xmm9     # beta in xmm9
    
    # Load gamma[j]
    mov %rax, %rcx
    add $3, %rcx
    imul $7, %rcx
    add $5, %rcx
    movsd (%r13, %rcx, 8), %xmm10
    
    # Load u[j]
    mov %rax, %rcx
    add $3, %rcx
    imul $7, %rcx
    add $1, %rcx
    movsd (%r13, %rcx, 8), %xmm11
    
    # z = d1 / (gamma[j] * p[j])
    movsd %xmm2, %xmm12
    mulsd %xmm10, %xmm12
    movsd %xmm14, %xmm13
    divsd %xmm12, %xmm13   # z in xmm13
    
    # f = max(0, min(1, (0.85 - beta) / (0.85 - 0.75)))
    movsd .Lval085(%rip), %xmm4
    subsd %xmm9, %xmm4     # 0.85 - beta
    movsd .Lval01(%rip), %xmm5
    divsd %xmm5, %xmm4
    
    xorpd %xmm12, %xmm12   # zero
    movsd .Lone(%rip), %xmm5
    maxsd %xmm12, %xmm4
    minsd %xmm5, %xmm4     # f in xmm4
    
    # Load u[j+1] and u[j-1]
    mov %rax, %rcx
    add $4, %rcx
    imul $7, %rcx
    add $1, %rcx
    movsd (%r13, %rcx, 8), %xmm3
    
    mov %rax, %rcx
    add $2, %rcx
    imul $7, %rcx
    add $1, %rcx
    movsd (%r13, %rcx, 8), %xmm2
    
    # Check if u[j+1] < u[j-1]
    ucomisd %xmm2, %xmm3
    jae .Lbranch_else
    
    # If u[j+1] < u[j-1]:
    # f = max(f, min(1, (0.75 - z) / (0.75 - 0.25)))
    movsd .Lval075(%rip), %xmm6
    subsd %xmm13, %xmm6    # 0.75 - z
    movsd .Lval05(%rip), %xmm7
    divsd %xmm7, %xmm6
    minsd %xmm5, %xmm6
    maxsd %xmm4, %xmm6
    movsd %xmm6, %xmm4     # update f
    jmp .Lupdate_m
    
.Lbranch_else:
    # else: f = 1
    movsd .Lone(%rip), %xmm4
    
.Lupdate_m:
    # m = min(m, f)
    minsd %xmm4, %xmm0
    
    # Next j iteration
    add $1, %r8
    jmp .Linner_loop
    
.Linner_done:
    # Store m to flat[i]
    movsd %xmm0, (%r14, %r15, 8)
    
    add $1, %r15
    jmp .Louter_loop
    
.Ldone_restore:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
.Ldone:
    ret

.section .rodata
.align 8
.Lzero: .double 0.0
.Lone: .double 1.0
.Lval085: .double 0.85
.Lval075: .double 0.75
.Lval01: .double 0.1
.Lval05: .double 0.5
.Lmin_d2: .double 1e-99
.Lmask_abs: .quad 0x7fffffffffffffff
