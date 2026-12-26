.section .rodata
.align 8
.LC_1e_99: .double 1e-99
.LC_0_85: .double 0.85
.LC_0_75: .double 0.75
.LC_0_25: .double 0.25
.LC_1_0: .double 1.0
.LC_0_1: .double 0.1
.LC_0_5: .double 0.5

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
    
    movsd .LC_1e_99(%rip), %xmm8
    movsd .LC_0_85(%rip), %xmm9
    movsd .LC_0_75(%rip), %xmm10
    movsd .LC_0_25(%rip), %xmm11
    movsd .LC_1_0(%rip), %xmm7
    
    xor %r15, %r15
    
.L_cell_loop:
    cmp %r12, %r15
    jge .L_finish
    
    movsd .LC_1_0(%rip), %xmm0  # m = 1.0
    
    mov %r15, %rbx
    sub $1, %rbx                # j = i - 1
    mov $0, %rcx                # inner loop counter
    
.L_j_loop:
    cmp $3, %rcx
    jge .L_j_done
    
    mov %rbx, %rdx
    add %rcx, %rdx              # j_actual = i - 1 + counter
    
    # Compute indices into q
    # Cell indices: j-2, j-1, j, j+1, j+2
    mov %rdx, %rax
    add $5, %rax                # j + 2 + 3 = j + 5
    imul $56, %rax              # (j+5) * 56
    movsd (%r13,%rax), %xmm1    # p[j+2] at offset 32 will be loaded below
    movsd 32(%r13,%rax), %xmm1
    
    mov %rdx, %rax
    add $4, %rax                # j + 1 + 3
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm2  # p[j+1]
    
    mov %rdx, %rax
    add $3, %rax                # j + 3
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm3  # p[j]
    
    mov %rdx, %rax
    add $2, %rax                # j - 1 + 3
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm4  # p[j-1]
    
    mov %rdx, %rax
    add $1, %rax                # j - 2 + 3
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm5  # p[j-2]
    
    # d1 = |p[j+1] - p[j-1]|
    movsd %xmm2, %xmm6
    subsd %xmm4, %xmm6
    # Use bit manipulation to get absolute value
    movq $0x7fffffffffffffff, %rax
    movq %rax, -8(%rsp)
    movsd -8(%rsp), %xmm14
    andpd %xmm14, %xmm6
    
    # d2 = |p[j+2] - p[j-2]|
    movsd %xmm1, %xmm14
    subsd %xmm5, %xmm14
    movq $0x7fffffffffffffff, %rax
    movq %rax, -8(%rsp)
    movsd -8(%rsp), %xmm15
    andpd %xmm15, %xmm14
    
    # beta = d1 / max(d2, 1e-99)
    maxsd %xmm8, %xmm14
    movsd %xmm6, %xmm15
    divsd %xmm14, %xmm15        # xmm15 = beta
    
    # Get gamma[j]
    mov %rdx, %rax
    add $3, %rax
    imul $56, %rax
    movsd 40(%r13,%rax), %xmm14  # gamma[j]
    
    # z = d1 / (gamma[j] * p[j])
    movsd %xmm6, %xmm13
    movsd %xmm14, %xmm12
    mulsd %xmm3, %xmm12
    divsd %xmm12, %xmm13        # xmm13 = z
    
    # f = max(0, min(1, (0.85 - beta) / 0.1))
    movsd .LC_0_85(%rip), %xmm12
    subsd %xmm15, %xmm12        # 0.85 - beta
    movsd .LC_0_1(%rip), %xmm14
    divsd %xmm14, %xmm12
    minsd .LC_1_0(%rip), %xmm12
    xorpd %xmm14, %xmm14
    maxsd %xmm14, %xmm12        # xmm12 = f
    
    # Get u[j+1] and u[j-1]
    mov %rdx, %rax
    add $4, %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm14   # u[j+1]
    
    mov %rdx, %rax
    add $2, %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm15   # u[j-1]
    
    # if u[j+1] < u[j-1]
    comisd %xmm15, %xmm14
    jae .L_else_branch
    
    # f = max(f, min(1, (0.75 - z) / 0.5))
    movsd .LC_0_75(%rip), %xmm14
    subsd %xmm13, %xmm14        # 0.75 - z
    movsd .LC_0_5(%rip), %xmm15
    divsd %xmm15, %xmm14
    minsd .LC_1_0(%rip), %xmm14
    maxsd %xmm12, %xmm14
    movsd %xmm14, %xmm12
    jmp .L_update_m
    
.L_else_branch:
    movsd .LC_1_0(%rip), %xmm12
    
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
