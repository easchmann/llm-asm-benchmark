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
    xorq %r15, %r15        # r15 = i
    
.Lloop_i:
    cmpq %r12, %r15
    jge .Ldone
    
    movsd .L_one(%rip), %xmm0  # min_value = 1.0
    
    movq %r15, %rcx
    subq $1, %rcx          # j = i - 1
    
.Lloop_j:
    cmpq %r15, %rcx
    jg .Lstore_result
    
    # Process cell j (in rcx)
    # Calculate offsets
    movq %rcx, %rax
    addq $3, %rax
    imulq $7, %rax         # offset for cell j in units of doubles
    
    # Get values for cell j
    movq %rax, %rbx
    imulq $8, %rbx
    movsd 32(%r13, %rbx), %xmm1  # p[j]
    movsd 8(%r13, %rbx), %xmm2   # v[j]
    movsd 40(%r13, %rbx), %xmm3  # gamma[j]
    
    # Get p[j-1]
    movq %rcx, %rbx
    subq $1, %rbx
    addq $3, %rbx
    imulq $7, %rbx
    imulq $8, %rbx
    movsd 32(%r13, %rbx), %xmm4  # p[j-1]
    
    # Get p[j+1] and v[j+1]
    movq %rcx, %rbx
    addq $1, %rbx
    addq $3, %rbx
    imulq $7, %rbx
    imulq $8, %rbx
    movsd 32(%r13, %rbx), %xmm5  # p[j+1]
    movsd 8(%r13, %rbx), %xmm6   # v[j+1]
    
    # Get v[j-1]
    movq %rcx, %rbx
    subq $1, %rbx
    addq $3, %rbx
    imulq $7, %rbx
    imulq $8, %rbx
    movsd 8(%r13, %rbx), %xmm7   # v[j-1]
    
    # Get p[j-2]
    movq %rcx, %rbx
    subq $2, %rbx
    addq $3, %rbx
    imulq $7, %rbx
    imulq $8, %rbx
    movsd 32(%r13, %rbx), %xmm8  # p[j-2]
    
    # Get p[j+2]
    movq %rcx, %rbx
    addq $2, %rbx
    addq $3, %rbx
    imulq $7, %rbx
    imulq $8, %rbx
    movsd 32(%r13, %rbx), %xmm9  # p[j+2]
    
    # d = |p[j+1] - p[j-1]|
    movsd %xmm5, %xmm10
    subsd %xmm4, %xmm10
    andpd .L_abs_mask(%rip), %xmm10
    
    # denominator = |p[j+2] - p[j-2]|
    movsd %xmm9, %xmm11
    subsd %xmm8, %xmm11
    andpd .L_abs_mask(%rip), %xmm11
    
    # Clamp denominator
    maxsd .L_min_denom(%rip), %xmm11
    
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
    
    # True case: compute max((0.85-beta)/0.1, (0.75-z)/0.5) clamped
    movsd .L_085(%rip), %xmm4
    subsd %xmm12, %xmm4
    divsd .L_010(%rip), %xmm4
    maxsd .L_zero(%rip), %xmm4
    minsd .L_one(%rip), %xmm4
    
    movsd .L_075(%rip), %xmm5
    subsd %xmm14, %xmm5
    divsd .L_050(%rip), %xmm5
    minsd .L_one(%rip), %xmm5
    maxsd .L_zero(%rip), %xmm5
    
    maxsd %xmm5, %xmm4
    jmp .Lupdate_min
    
.Lelse_case:
    # value = 1.0
    movsd .L_one(%rip), %xmm4
    
.Lupdate_min:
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
.align 16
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
.L_abs_mask:
    .quad 0x7fffffffffffffff
