.section .text
.globl spark_flattening

spark_flattening:
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp  # Allocate space for min_val
    
    movq %rdi, %r12  # r12 = n
    movq %rsi, %r13  # r13 = q pointer
    movq %rdx, %r14  # r14 = flat pointer
    
    xorq %r15, %r15  # r15 = i = 0
    
.L_cell_loop:
    cmpq %r12, %r15
    jge .L_end
    
    # Initialize min_val to 1.0
    leaq .L_one(%rip), %rax
    movsd (%rax), %xmm0
    movsd %xmm0, (%rsp)
    
    # j ranges from i-1 to i+1, using counter
    xorq %rcx, %rcx  # counter = 0
    
.L_j_loop:
    cmpq $3, %rcx
    jge .L_j_done
    
    movq %r15, %rbx
    addq %rcx, %rbx
    subq $1, %rbx    # rbx = i + counter - 1 = j
    
    # Load v[j+1] = cell (j+4) at offset 8 (x-velocity)
    movq %rbx, %rax
    addq $4, %rax
    imulq $56, %rax  # 7*8
    addq $8, %rax
    movsd (%r13, %rax), %xmm1
    
    # Load v[j-1] = cell (j+2) at offset 8
    movq %rbx, %rax
    addq $2, %rax
    imulq $56, %rax
    addq $8, %rax
    movsd (%r13, %rax), %xmm2
    
    # Check if v[j+1] < v[j-1]
    ucomisd %xmm2, %xmm1
    jae .L_velocity_not_less
    
    # v[j+1] < v[j-1]: compute formula
    
    # Load p[j+1] = cell (j+4) at offset 32 (pressure)
    movq %rbx, %rax
    addq $4, %rax
    imulq $56, %rax
    addq $32, %rax
    movsd (%r13, %rax), %xmm1
    
    # Load p[j-1] = cell (j+2) at offset 32
    movq %rbx, %rax
    addq $2, %rax
    imulq $56, %rax
    addq $32, %rax
    movsd (%r13, %rax), %xmm2
    
    # d = |p[j+1] - p[j-1]|
    subsd %xmm2, %xmm1
    leaq .L_abs_mask(%rip), %rax
    andpd (%rax), %xmm1
    movsd %xmm1, %xmm0  # save d in xmm0
    
    # Load p[j+2] = cell (j+5) at offset 32
    movq %rbx, %rax
    addq $5, %rax
    imulq $56, %rax
    addq $32, %rax
    movsd (%r13, %rax), %xmm2
    
    # Load p[j-2] = cell (j+1) at offset 32
    movq %rbx, %rax
    addq $1, %rax
    imulq $56, %rax
    addq $32, %rax
    movsd (%r13, %rax), %xmm3
    
    # |p[j+2] - p[j-2]|
    subsd %xmm3, %xmm2
    leaq .L_abs_mask(%rip), %rax
    andpd (%rax), %xmm2
    
    # beta_denom = max(|p[j+2] - p[j-2]|, 1e-99)
    leaq .L_min_beta_denom(%rip), %rax
    movsd (%rax), %xmm3
    maxsd %xmm3, %xmm2
    
    # beta = d / beta_denom
    movsd %xmm0, %xmm3
    divsd %xmm2, %xmm3
    
    # Load p[j] and gamma[j] = cell (j+3)
    movq %rbx, %rax
    addq $3, %rax
    imulq $56, %rax
    addq $32, %rax
    movsd (%r13, %rax), %xmm4
    
    # Load gamma[j] at offset 40 (index 5)
    movq %rbx, %rax
    addq $3, %rax
    imulq $56, %rax
    addq $40, %rax
    movsd (%r13, %rax), %xmm5
    
    # z = d / (gamma[j] * p[j])
    mulsd %xmm4, %xmm5
    movsd %xmm0, %xmm4
    divsd %xmm5, %xmm4
    
    # A = (0.85 - beta) / 0.1
    leaq .L_085(%rip), %rax
    movsd (%rax), %xmm5
    subsd %xmm3, %xmm5
    leaq .L_01(%rip), %rax
    divsd (%rax), %xmm5
    
    # Clamp A to [0, 1]
    xorpd %xmm6, %xmm6
    maxsd %xmm6, %xmm5
    leaq .L_one(%rip), %rax
    movsd (%rax), %xmm6
    minsd %xmm6, %xmm5
    
    # B = (0.75 - z) / 0.5
    leaq .L_075(%rip), %rax
    movsd (%rax), %xmm6
    subsd %xmm4, %xmm6
    leaq .L_05(%rip), %rax
    divsd (%rax), %xmm6
    
    # Clamp B to [0, 1]
    xorpd %xmm7, %xmm7
    maxsd %xmm7, %xmm6
    leaq .L_one(%rip), %rax
    movsd (%rax), %xmm7
    minsd %xmm7, %xmm6
    
    # value_j = max(A, B)
    maxsd %xmm6, %xmm5
    
    jmp .L_update_min
    
.L_velocity_not_less:
    leaq .L_one(%rip), %rax
    movsd (%rax), %xmm5
    
.L_update_min:
    movsd (%rsp), %xmm7
    minsd %xmm5, %xmm7
    movsd %xmm7, (%rsp)
    
    incq %rcx
    jmp .L_j_loop
    
.L_j_done:
    movsd (%rsp), %xmm7
    movsd %xmm7, (%r14, %r15, 8)
    
    incq %r15
    jmp .L_cell_loop
    
.L_end:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret

.section .rodata
.align 16
.L_one:
    .double 1.0
.L_085:
    .double 0.85
.L_075:
    .double 0.75
.L_01:
    .double 0.1
.L_05:
    .double 0.5
.L_abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.L_min_beta_denom:
    .double 1e-99
