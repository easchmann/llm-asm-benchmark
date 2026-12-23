.globl ni_flattening

ni_flattening:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    sub $64, %rsp
    
    # Arguments: rdi=n, rsi=q, rdx=flat
    
    # Store constants on stack
    movsd .LC0(%rip), %xmm0
    movsd %xmm0, -8(%rbp)           # 0.85
    movsd .LC1(%rip), %xmm0
    movsd %xmm0, -16(%rbp)          # 0.10
    movsd .LC2(%rip), %xmm0
    movsd %xmm0, -24(%rbp)          # 0.75
    movsd .LC3(%rip), %xmm0
    movsd %xmm0, -32(%rbp)          # 0.50
    movsd .LC4(%rip), %xmm0
    movsd %xmm0, -40(%rbp)          # 1.0
    movsd .LC5(%rip), %xmm0
    movsd %xmm0, -48(%rbp)          # 1e-99
    movsd .LC6(%rip), %xmm0
    movsd %xmm0, -56(%rbp)          # -1.0
    xorpd %xmm0, %xmm0
    movsd %xmm0, -64(%rbp)          # 0.0
    
    xor %r8, %r8                    # i = 0
    
.loop:
    cmp %r8, %rdi
    jle .done
    
    mov %r8, %rax
    add $2, %rax
    imul $56, %rax
    
    # Load all needed values
    movsd 32(%rsi,%rax), %xmm0      # p[i]
    movsd -24(%rsi,%rax), %xmm1     # p[i-1]
    movsd -80(%rsi,%rax), %xmm2     # p[i-2]
    movsd 88(%rsi,%rax), %xmm3      # p[i+1]
    movsd 144(%rsi,%rax), %xmm4     # p[i+2]
    movsd 40(%rsi,%rax), %xmm5      # gamma[i]
    movsd 8(%rsi,%rax), %xmm6       # vx[i]
    movsd 64(%rsi,%rax), %xmm7      # vx[i+1]
    
    # d = |p[i+1] - p[i-1]|
    subsd %xmm1, %xmm3              # xmm3 = p[i+1] - p[i-1]
    movsd %xmm3, %xmm8
    movsd -64(%rbp), %xmm9          # 0.0
    comisd %xmm9, %xmm8
    jae .d_positive_skip
    movsd -56(%rbp), %xmm9          # -1.0
    mulsd %xmm9, %xmm3
.d_positive_skip:
    # xmm3 = d
    
    # d2 = |p[i+2] - p[i-2]|
    subsd %xmm2, %xmm4              # xmm4 = p[i+2] - p[i-2]
    movsd -64(%rbp), %xmm9          # 0.0
    comisd %xmm9, %xmm4
    jae .d2_positive_skip
    movsd -56(%rbp), %xmm9          # -1.0
    mulsd %xmm9, %xmm4
.d2_positive_skip:
    # xmm4 = d2
    
    # b = d / max(d2, 1e-99)
    movsd -48(%rbp), %xmm8          # 1e-99
    comisd %xmm8, %xmm4
    jae .d2_ok
    movsd %xmm8, %xmm4
.d2_ok:
    movsd %xmm3, %xmm8
    divsd %xmm4, %xmm8              # xmm8 = b
    
    # z = d / (gamma * p[i])
    movsd %xmm5, %xmm9
    mulsd %xmm0, %xmm9              # gamma * p[i]
    movsd %xmm3, %xmm10
    divsd %xmm9, %xmm10             # xmm10 = z
    
    # Check vx[i+1] < vx[i]
    comisd %xmm6, %xmm7
    jae .is_flat_one
    
    # vx[i+1] < vx[i]
    
    # expr1 = max(0, min(1, (0.85 - b) / 0.10))
    movsd -8(%rbp), %xmm1           # 0.85
    subsd %xmm8, %xmm1              # 0.85 - b
    movsd -16(%rbp), %xmm9          # 0.10
    divsd %xmm9, %xmm1              # (0.85 - b) / 0.10
    
    movsd -64(%rbp), %xmm9          # 0.0
    comisd %xmm9, %xmm1
    jae .e1_not_negative
    movsd %xmm9, %xmm1
.e1_not_negative:
    movsd -40(%rbp), %xmm9          # 1.0
    comisd %xmm9, %xmm1
    jbe .e1_clamped_high
    movsd %xmm9, %xmm1
.e1_clamped_high:
    # xmm1 = expr1
    
    # expr2 = min(1, (0.75 - z) / 0.50)
    movsd -24(%rbp), %xmm2          # 0.75
    subsd %xmm10, %xmm2             # 0.75 - z
    movsd -32(%rbp), %xmm9          # 0.50
    divsd %xmm9, %xmm2              # (0.75 - z) / 0.50
    
    movsd -40(%rbp), %xmm9          # 1.0
    comisd %xmm9, %xmm2
    jbe .e2_capped
    movsd %xmm9, %xmm2
.e2_capped:
    # xmm2 = expr2
    
    # result = max(expr1, expr2)
    comisd %xmm2, %xmm1
    jae .use_e1_max
    movsd %xmm2, %xmm1
.use_e1_max:
    
    # cap result at 1
    movsd -40(%rbp), %xmm9
    comisd %xmm9, %xmm1
    jbe .result_ok
    movsd %xmm9, %xmm1
.result_ok:
    jmp .store_flat
    
.is_flat_one:
    movsd -40(%rbp), %xmm1          # 1.0
    
.store_flat:
    mov %r8, %rax
    imul $8, %rax
    movsd %xmm1, (%rdx,%rax)
    
    inc %r8
    jmp .loop
    
.done:
    add $64, %rsp
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.LC0: .double 0.85
.LC1: .double 0.10
.LC2: .double 0.75
.LC3: .double 0.50
.LC4: .double 1.0
.LC5: .double 1e-99
.LC6: .double -1.0
