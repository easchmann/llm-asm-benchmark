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
    
    # Precompute constants
    movsd .LC1(%rip), %xmm15    # 1e-99
    movsd .LC2(%rip), %xmm14    # 0.85
    movsd .LC3(%rip), %xmm13    # 0.75
    movsd .LC4(%rip), %xmm12    # 0.25
    
    xor %r15, %r15              # i = 0
    
.L_outer_loop:
    cmp %r12, %r15
    jge .L_done
    
    movsd .LC0(%rip), %xmm0     # m = 1.0
    
    # Inner loop: j = i-1, i, i+1
    mov $-1, %rbx               # j offset
    
.L_inner_loop:
    cmp $2, %rbx
    jgt .L_inner_done
    
    # Calculate indices for accessing q
    # cell j: index in q array = 7 * (j + 3)
    # cell j+1: index = 7 * (j + 1 + 3) = 7 * (j + 4)
    # cell j-1: index = 7 * (j - 1 + 3) = 7 * (j + 2)
    # cell j+2: index = 7 * (j + 2 + 3) = 7 * (j + 5)
    # cell j-2: index = 7 * (j - 2 + 3) = 7 * (j + 1)
    
    mov %r15, %rax
    add %rbx, %rax              # rax = i + j (absolute cell index for j)
    
    # d1 = |p[j+1] - p[j-1]|
    # p is at offset 4 (5th element: density, vx, vy, vz, pressure)
    mov %rax, %rcx
    add $1, %rcx                # j+1
    mov %rcx, %r8
    add $3, %r8                 # index offset
    imul $56, %r8               # 7 doubles * 8 bytes
    movsd 32(%r13, %r8), %xmm1  # p[j+1]
    
    mov %rax, %rcx
    sub $1, %rcx                # j-1
    mov %rcx, %r8
    add $3, %r8
    imul $56, %r8
    movsd 32(%r13, %r8), %xmm2  # p[j-1]
    
    subsd %xmm2, %xmm1
    movsd %xmm1, %xmm10         # xmm10 = p[j+1] - p[j-1]
    
    andpd .LC5(%rip), %xmm10    # absolute value
    
    # d2 = |p[j+2] - p[j-2]|
    mov %rax, %rcx
    add $2, %rcx                # j+2
    mov %rcx, %r8
    add $3, %r8
    imul $56, %r8
    movsd 32(%r13, %r8), %xmm3  # p[j+2]
    
    mov %rax, %rcx
    sub $2, %rcx                # j-2
    mov %rcx, %r8
    add $3, %r8
    imul $56, %r8
    movsd 32(%r13, %r8), %xmm4  # p[j-2]
    
    subsd %xmm4, %xmm3
    andpd .LC5(%rip), %xmm3     # absolute value (d2)
    
    # beta = d1 / max(d2, 1e-99)
    maxsd %xmm15, %xmm3
    movsd %xmm10, %xmm5
    divsd %xmm3, %xmm5          # xmm5 = beta
    
    # z = d1 / (gamma[j] * p[j])
    mov %rax, %rcx
    add $3, %rcx
    imul $56, %rcx
    movsd 40(%r13, %rcx), %xmm6  # gamma[j] (offset 5)
    movsd 32(%r13, %rcx), %xmm7  # p[j]
    mulsd %xmm6, %xmm7
    movsd %xmm10, %xmm8
    divsd %xmm7, %xmm8          # xmm8 = z
    
    # f = max(0, min(1, (0.85 - beta) / (0.85 - 0.75)))
    movsd %xmm14, %xmm9         # 0.85
    subsd %xmm5, %xmm9
    movsd .LC6(%rip), %xmm11    # 0.1 (0.85 - 0.75)
    divsd %xmm11, %xmm9
    xorpd %xmm11, %xmm11
    movsd .LC0(%rip), %xmm11    # 1.0
    minsd %xmm11, %xmm9
    xorpd %xmm11, %xmm11
    maxsd %xmm11, %xmm9         # xmm9 = f
    
    # Check u[j+1] < u[j-1]
    mov %rax, %rcx
    add $1, %rcx                # j+1
    mov %rcx, %r8
    add $3, %r8
    imul $56, %r8
    movsd 8(%r13, %r8), %xmm2   # u[j+1] (offset 1)
    
    mov %rax, %rcx
    sub $1, %rcx                # j-1
    mov %rcx, %r8
    add $3, %r8
    imul $56, %r8
    movsd 8(%r13, %r8), %xmm3   # u[j-1]
    
    ucomisd %xmm3, %xmm2
    jae .L_else_branch
    
    # if u[j+1] < u[j-1]:
    movsd %xmm13, %xmm11        # 0.75
    subsd %xmm8, %xmm11
    movsd .LC7(%rip), %xmm4     # 0.5 (0.75 - 0.25)
    divsd %xmm4, %xmm11
    movsd .LC0(%rip), %xmm4     # 1.0
    minsd %xmm4, %xmm11
    minsd %xmm11, %xmm9
    jmp .L_endif
    
.L_else_branch:
    # else: f = 1
    movsd .LC0(%rip), %xmm9     # f = 1.0
    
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
.LC0: .double 1.0
.LC1: .double 1e-99
.LC2: .double 0.85
.LC3: .double 0.75
.LC4: .double 0.25
.LC5: .quad 0x7fffffffffffffff
.LC6: .double 0.1
.LC7: .double 0.5
