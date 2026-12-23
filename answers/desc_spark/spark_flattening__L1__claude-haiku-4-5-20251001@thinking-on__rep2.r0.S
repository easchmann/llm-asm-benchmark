.globl spark_flattening

spark_flattening:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    sub $8, %rsp
    
    test %rdi, %rdi
    jle .done
    
    # Load constants
    movsd .one(%rip), %xmm15      # 1.0
    movsd .epsilon(%rip), %xmm14  # 1e-99
    movsd .c085(%rip), %xmm13     # 0.85
    movsd .c075(%rip), %xmm12     # 0.75
    movsd .c010(%rip), %xmm10     # 0.10
    movsd .c050(%rip), %xmm9      # 0.50
    
    xor %r8, %r8                  # i = 0
    
.outer_loop:
    cmp %r8, %rdi
    jge .done
    
    movapd %xmm15, %xmm1          # m = 1.0
    
    mov %r8, %r9
    dec %r9                        # j = i - 1
    
.inner_loop:
    # Check if j > i + 1
    mov %r8, %r10
    add $2, %r10
    cmp %r10, %r9
    jg .inner_loop_end
    
    # Compute base offsets for cells j-2, j-1, j, j+1, j+2
    mov %r9, %rax
    imul $56, %rax
    add $168, %rax                # base for cell j
    
    mov %rax, %rbx
    sub $56, %rbx                 # base for cell j-1
    
    mov %rax, %rcx
    add $56, %rcx                 # base for cell j+1
    
    mov %rax, %r10
    sub $112, %r10                # base for cell j-2
    
    mov %rax, %r11
    add $112, %r11                # base for cell j+2
    
    # Load pressures (field 4, offset 32)
    movsd 32(%rsi, %r10), %xmm0  # p[j-2]
    movsd 32(%rsi, %rbx), %xmm2  # p[j-1]
    movsd 32(%rsi, %rax), %xmm3  # p[j]
    movsd 32(%rsi, %rcx), %xmm4  # p[j+1]
    movsd 32(%rsi, %r11), %xmm5  # p[j+2]
    
    # d1 = |p[j+1] - p[j-1]|
    movapd %xmm4, %xmm6
    subsd %xmm2, %xmm6
    andpd .abs_mask(%rip), %xmm6
    
    # d2 = |p[j+2] - p[j-2]|
    movapd %xmm5, %xmm8
    subsd %xmm0, %xmm8
    andpd .abs_mask(%rip), %xmm8
    
    # beta = d1 / max(d2, 1e-99)
    maxsd %xmm14, %xmm8
    movapd %xmm6, %xmm0
    divsd %xmm8, %xmm0
    
    # Load gamma[j] (field 5, offset 40)
    movsd 40(%rsi, %rax), %xmm8
    
    # z = d1 / (gamma[j] * p[j])
    movapd %xmm8, %xmm2
    mulsd %xmm3, %xmm2
    movapd %xmm6, %xmm4
    divsd %xmm2, %xmm4
    
    # f = max(0, min(1, (0.85 - beta) / 0.10))
    movapd %xmm13, %xmm2
    subsd %xmm0, %xmm2
    divsd %xmm10, %xmm2
    xorpd %xmm5, %xmm5
    maxsd %xmm5, %xmm2
    minsd %xmm15, %xmm2
    
    # Load u[j-1] and u[j+1] (field 1, offset 8)
    movsd 8(%rsi, %rbx), %xmm6   # u[j-1]
    movsd 8(%rsi, %rcx), %xmm7   # u[j+1]
    
    # Check if u[j+1] < u[j-1]
    ucomisd %xmm6, %xmm7
    jnb .else_branch
    
    # if u[j+1] < u[j-1]
    # f = max(f, min(1, (0.75 - z) / 0.50))
    movapd %xmm12, %xmm5
    subsd %xmm4, %xmm5
    divsd %xmm9, %xmm5
    xorpd %xmm0, %xmm0
    maxsd %xmm0, %xmm5
    minsd %xmm15, %xmm5
    maxsd %xmm2, %xmm5
    movapd %xmm5, %xmm2
    jmp .branch_end
    
.else_branch:
    # else: f = 1
    movapd %xmm15, %xmm2
    
.branch_end:
    # m = min(m, f)
    minsd %xmm2, %xmm1
    
    inc %r9
    jmp .inner_loop
    
.inner_loop_end:
    movsd %xmm1, (%rdx, %r8, 8)
    inc %r8
    jmp .outer_loop
    
.done:
    add $8, %rsp
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.one:
    .double 1.0
.epsilon:
    .double 1e-99
.c085:
    .double 0.85
.c075:
    .double 0.75
.c010:
    .double 0.10
.c050:
    .double 0.50
.abs_mask:
    .quad 0x7fffffffffffffff
