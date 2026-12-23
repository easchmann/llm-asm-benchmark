.section .rodata
.align 8
LC_1e_99: .double 1e-99
LC_0_85: .double 0.85
LC_0_75: .double 0.75
LC_0_25: .double 0.25
LC_1_0: .double 1.0
LC_0_1: .double 0.1
LC_0_5: .double 0.5
LC_sign_mask: .quad 0x7fffffffffffffff

.section .text
.globl spark_flattening
.type spark_flattening, @function

spark_flattening:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $32, %rsp
    
    mov %rdi, %r12              # r12 = n
    mov %rsi, %r13              # r13 = q
    mov %rdx, %r14              # r14 = flat
    
    xor %r15, %r15              # r15 = i (outer loop counter)
    
.L_cell_loop:
    cmp %r12, %r15
    jge .L_finish
    
    movsd LC_1_0(%rip), %xmm0   # m = 1.0
    
    mov $-1, %rcx               # j offset: -1, 0, 1
    
.L_j_loop:
    cmp $2, %rcx
    jg .L_j_done
    
    mov %r15, %rax
    add %rcx, %rax              # j_cell = i + offset
    add $3, %rax                # cell index in q array (accounting for guard cells)
    
    # Load pressure values: p[j-2], p[j-1], p[j], p[j+1], p[j+2]
    # Pressure is at offset 32 (4 * 8 bytes) in each cell
    # Cell stride is 56 bytes (7 doubles)
    
    mov %rax, %rbx
    sub $2, %rbx                # j-2 cell index
    imul $56, %rbx
    movsd 32(%r13,%rbx), %xmm1  # p[j-2]
    
    mov %rax, %rbx
    sub $1, %rbx                # j-1 cell index
    imul $56, %rbx
    movsd 32(%r13,%rbx), %xmm2  # p[j-1]
    
    mov %rax, %rbx
    imul $56, %rbx
    movsd 32(%r13,%rbx), %xmm3  # p[j]
    movsd 8(%r13,%rbx), %xmm4   # u[j]
    movsd 40(%r13,%rbx), %xmm5  # gamma[j]
    
    mov %rax, %rbx
    add $1, %rbx                # j+1 cell index
    imul $56, %rbx
    movsd 32(%r13,%rbx), %xmm6  # p[j+1]
    movsd 8(%r13,%rbx), %xmm7   # u[j+1]
    
    mov %rax, %rbx
    add $2, %rbx                # j+2 cell index
    imul $56, %rbx
    movsd 32(%r13,%rbx), %xmm8  # p[j+2]
    
    # Compute d1 = |p[j+1] - p[j-1]|
    movsd %xmm6, %xmm9
    subsd %xmm2, %xmm9
    movsd LC_sign_mask(%rip), %xmm14
    andpd %xmm14, %xmm9         # absolute value
    
    # Compute d2 = |p[j+2] - p[j-2]|
    movsd %xmm8, %xmm10
    subsd %xmm1, %xmm10
    andpd %xmm14, %xmm10        # absolute value
    
    # beta = d1 / max(d2, 1e-99)
    movsd LC_1e_99(%rip), %xmm11
    maxsd %xmm11, %xmm10
    movsd %xmm9, %xmm11
    divsd %xmm10, %xmm11        # xmm11 = beta
    
    # z = d1 / (gamma[j] * p[j])
    movsd %xmm5, %xmm12
    mulsd %xmm3, %xmm12
    movsd %xmm9, %xmm13
    divsd %xmm12, %xmm13        # xmm13 = z
    
    # f = max(0, min(1, (0.85 - beta) / 0.1))
    movsd LC_0_85(%rip), %xmm12
    subsd %xmm11, %xmm12        # 0.85 - beta
    movsd LC_0_1(%rip), %xmm15
    divsd %xmm15, %xmm12
    movsd LC_1_0(%rip), %xmm15
    minsd %xmm15, %xmm12
    xorpd %xmm15, %xmm15
    maxsd %xmm15, %xmm12        # xmm12 = f
    
    # Check if u[j+1] < u[j-1]
    # u[j-1] is in xmm2's corresponding cell, load it
    mov %rax, %rbx
    sub $1, %rbx
    imul $56, %rbx
    movsd 8(%r13,%rbx), %xmm14  # u[j-1]
    
    comisd %xmm14, %xmm7        # compare u[j+1] with u[j-1]
    jae .L_else_branch
    
    # if u[j+1] < u[j-1]: f = max(f, min(1, (0.75 - z) / 0.5))
    movsd LC_0_75(%rip), %xmm15
    subsd %xmm13, %xmm15        # 0.75 - z
    movsd LC_0_5(%rip), %xmm10
    divsd %xmm10, %xmm15
    movsd LC_1_0(%rip), %xmm10
    minsd %xmm10, %xmm15
    maxsd %xmm12, %xmm15
    movsd %xmm15, %xmm12
    jmp .L_update_m
    
.L_else_branch:
    movsd LC_1_0(%rip), %xmm12
    
.L_update_m:
    minsd %xmm12, %xmm0
    
    add $1, %rcx
    jmp .L_j_loop
    
.L_j_done:
    movsd %xmm0, (%r14,%r15,8)
    add $1, %r15
    jmp .L_cell_loop
    
.L_finish:
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
