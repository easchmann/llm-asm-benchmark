.globl spark_flattening

spark_flattening:
    # Arguments:
    # rdi = n
    # rsi = q
    # rdx = flat
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    testq %rdi, %rdi
    jle .Ldone
    
    movq %rdi, %r12        # r12 = n
    movq %rsi, %r13        # r13 = q
    movq %rdx, %r14        # r14 = flat
    xorq %r15, %r15        # r15 = i (loop counter for cells 0 to n-1)
    
.Lloop_i:
    cmpq %r12, %r15
    jge .Ldone
    
    movsd .L_one(%rip), %xmm0  # min_value = 1.0
    
    movq %r15, %rcx
    subq $1, %rcx          # j starts at i - 1
    
.Lloop_j:
    # j should go from i-1 to i+1, so continue while j <= i+1
    movq %r15, %rax
    addq $1, %rax
    cmpq %rax, %rcx
    jg .Lstore_result
    
    # Process cell j (in rcx)
    # Calculate q array indices: q[7*(j+3)+field]
    # Density=0, vx=1, vy=2, vz=3, pressure=4, gamma=5, eint=6
    
    # Get p[j], v[j], gamma[j]
    movq %rcx, %rax
    addq $3, %rax
    imulq $56, %rax        # 7 * 8 bytes per cell
    
    movsd 32(%r13, %rax), %xmm1   # p[j] (field 4 * 8 = 32)
    movsd 8(%r13, %rax), %xmm2    # v[j] (field 1 * 8 = 8)
    movsd 40(%r13, %rax), %xmm3   # gamma[j] (field 5 * 8 = 40)
    
    # Get p[j-1]
    movq %rcx, %rax
    subq $1, %rax
    addq $3, %rax
    imulq $56, %rax
    movsd 32(%r13, %rax), %xmm4   # p[j-1]
    
    # Get p[j+1], v[j+1]
    movq %rcx, %rax
    addq $1, %rax
    addq $3, %rax
    imulq $56, %rax
    movsd 32(%r13, %rax), %xmm5   # p[j+1]
    movsd 8(%r13, %rax), %xmm6    # v[j+1]
    
    # Get v[j-1]
    movq %rcx, %rax
    subq $1, %rax
    addq $3, %rax
    imulq $56, %rax
    movsd 8(%r13, %rax), %xmm7    # v[j-1]
    
    # Get p[j-2]
    movq %rcx, %rax
    subq $2, %rax
    addq $3, %rax
    imulq $56, %rax
    movsd 32(%r13, %rax), %xmm8   # p[j-2]
    
    # Get p[j+2]
    movq %rcx, %rax
    addq $2, %rax
    addq $3, %rax
    imulq $56, %rax
    movsd 32(%r13, %rax), %xmm9   # p[j+2]
    
    # Save xmm0 (min_value) to stack
    subq $8, %rsp
    movsd %xmm0, (%rsp)
    
    # d = |p[j+1] - p[j-1]|
    movsd %xmm5, %xmm10
    subsd %xmm4, %xmm10
    andpd .L_abs_mask(%rip), %xmm10
    
    # denominator = |p[j+2] - p[j-2]|
    movsd %xmm9, %xmm11
    subsd %xmm8, %xmm11
    andpd .L_abs_mask(%rip), %xmm11
    
    # Clamp denominator to at least 1e-99
    movsd .L_min_denom(%rip), %xmm4
    maxsd %xmm11, %xmm4
    movsd %xmm4, %xmm11
    
    # beta = d / denominator
    movsd %xmm10, %xmm12
    divsd %xmm11, %xmm12
    
    # z = d / (gamma * p[j])
    movsd %xmm3, %xmm13
    mulsd %xmm1, %xmm13
    movsd %xmm10, %xmm14
    divsd %xmm13, %xmm14
    
    # Check: v[j+1] < v[j-1]?
    comisd %xmm7, %xmm6
    jae .Lelse_case
    
    # True case: compute max of two expressions, clamped
    # (0.85 - beta) / 0.1, clamped to [0, 1]
    movsd .L_085(%rip), %xmm4
    subsd %xmm12, %xmm4
    divsd .L_010(%rip), %xmm4
    maxsd .L_zero(%rip), %xmm4
    minsd .L_one(%rip), %xmm4
    
    # (0.75 - z) / 0.5, capped at 1, clamped to [0, 1]
    movsd .L_075(%rip), %xmm5
    subsd %xmm14, %xmm5
    divsd .L_050(%rip), %xmm5
    minsd .L_one(%rip), %xmm5
    maxsd .L_zero(%rip), %xmm5
    
    # Take max of the two
    maxsd %xmm5, %xmm4
    jmp .Lupdate_min
    
.Lelse_case:
    # value = 1.0
    movsd .L_one(%rip), %xmm4
    
.Lupdate_min:
    # Load min_value from stack
    movsd (%rsp), %xmm0
    addq $8, %rsp
    
    minsd %xmm4, %xmm0
    
    incq %rcx
    jmp .Lloop_j
    
.Lstore_result:
    movq %r15, %rax
    movsd %xmm0, (%r14, %rax, 8)
    
    incq %r15
    jmp .Lloop_i
    
.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.L_zero:
    .double 0.0
.L_one:
    .double 1.0
.L_010:
    .double 0.1
.L_050:
    .double 0.5
.L_075:
    .double 0.75
.L_085:
    .double 0.85
.L_min_denom:
    .double 1e-99
.align 16
.L_abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
