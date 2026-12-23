.section .text
.globl spark_flattening

spark_flattening:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp
    
    movq %rdi, %r12  # r12 = n
    movq %rsi, %r13  # r13 = q
    movq %rdx, %r14  # r14 = flat
    
    xorq %r15, %r15  # r15 = i
    
.L_loop_i:
    cmpq %r12, %r15
    jge .L_end
    
    # Initialize min_val to 1.0
    leaq .L_one(%rip), %rax
    movsd (%rax), %xmm14
    movsd %xmm14, (%rsp)
    
    xorq %rcx, %rcx  # rcx = counter for j loop
    
.L_loop_j:
    cmpq $3, %rcx
    jge .L_j_done
    
    # j = i - 1 + counter
    movq %r15, %rbx
    addq %rcx, %rbx
    subq $1, %rbx  # rbx = j
    
    # Load v[j+1] (x-velocity of cell j+1)
    movq %rbx, %rax
    addq $4, %rax      # cell j+1+3 = j+4
    imulq $56, %rax    # byte offset for cell
    addq $8, %rax      # x-velocity is at offset 8
    movsd (%r13,%rax), %xmm0
    
    # Load v[j-1] (x-velocity of cell j-1)
    movq %rbx, %rax
    addq $2, %rax      # cell j-1+3 = j+2
    imulq $56, %rax
    addq $8, %rax
    movsd (%r13,%rax), %xmm1
    
    # Check if v[j+1] < v[j-1]
    ucomisd %xmm1, %xmm0
    jae .L_velocity_not_less
    
    # Velocity condition is TRUE, compute formulas
    
    # Load p[j+1] (pressure)
    movq %rbx, %rax
    addq $4, %rax
    imulq $56, %rax
    addq $32, %rax
    movsd (%r13,%rax), %xmm2
    
    # Load p[j-1] (pressure)
    movq %rbx, %rax
    addq $2, %rax
    imulq $56, %rax
    addq $32, %rax
    movsd (%r13,%rax), %xmm3
    
    # d = |p[j+1] - p[j-1]|
    subsd %xmm3, %xmm2
    leaq .L_abs_mask(%rip), %rax
    andpd (%rax), %xmm2
    movsd %xmm2, %xmm4  # save d in xmm4
    
    # Load p[j+2] (pressure)
    movq %rbx, %rax
    addq $5, %rax
    imulq $56, %rax
    addq $32, %rax
    movsd (%r13,%rax), %xmm5
    
    # Load p[j-2] (pressure)
    movq %rbx, %rax
    addq $1, %rax
    imulq $56, %rax
    addq $32, %rax
    movsd (%r13,%rax), %xmm6
    
    # denominator = |p[j+2] - p[j-2]|
    subsd %xmm6, %xmm5
    leaq .L_abs_mask(%rip), %rax
    andpd (%rax), %xmm5
    
    # beta_denom = max(denominator, 1e-99)
    leaq .L_1e99(%rip), %rax
    movsd (%rax), %xmm6
    maxsd %xmm6, %xmm5
    
    # beta = d / beta_denom
    movsd %xmm4, %xmm6
    divsd %xmm5, %xmm6
    
    # Load p[j] and gamma[j] from cell j+3
    movq %rbx, %rax
    addq $3, %rax
    imulq $56, %rax
    # p[j]
    movsd 32(%r13,%rax), %xmm7
    # gamma[j]
    movsd 40(%r13,%rax), %xmm8
    
    # z = d / (gamma[j] * p[j])
    mulsd %xmm7, %xmm8
    movsd %xmm4, %xmm9
    divsd %xmm8, %xmm9
    
    # A = (0.85 - beta) / 0.1, clamped to [0, 1]
    leaq .L_085(%rip), %rax
    movsd (%rax), %xmm10
    subsd %xmm6, %xmm10
    leaq .L_01(%rip), %rax
    movsd (%rax), %xmm11
    divsd %xmm11, %xmm10
    xorpd %xmm11, %xmm11
    maxsd %xmm11, %xmm10
    leaq .L_one(%rip), %rax
    movsd (%rax), %xmm11
    minsd %xmm11, %xmm10
    
    # B = (0.75 - z) / 0.5, clamped to [0, 1]
    leaq .L_075(%rip), %rax
    movsd (%rax), %xmm11
    subsd %xmm9, %xmm11
    leaq .L_05(%rip), %rax
    movsd (%rax), %xmm12
    divsd %xmm12, %xmm11
    xorpd %xmm12, %xmm12
    maxsd %xmm12, %xmm11
    leaq .L_one(%rip), %rax
    movsd (%rax), %xmm12
    minsd %xmm12, %xmm11
    
    # value_j = max(A, B)
    maxsd %xmm11, %xmm10
    movsd %xmm10, %xmm13
    
    jmp .L_update_min
    
.L_velocity_not_less:
    leaq .L_one(%rip), %rax
    movsd (%rax), %xmm13
    
.L_update_min:
    # min_val = min(min_val, value_j)
    movsd (%rsp), %xmm14
    minsd %xmm13, %xmm14
    movsd %xmm14, (%rsp)
    
    incq %rcx
    jmp .L_loop_j
    
.L_j_done:
    # Store flat[i]
    movsd (%rsp), %xmm14
    movsd %xmm14, (%r14,%r15,8)
    
    incq %r15
    jmp .L_loop_i
    
.L_end:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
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
.L_1e99:
    .double 1e-99
.align 16
.L_abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
