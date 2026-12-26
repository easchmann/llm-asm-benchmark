.globl ni_flattening

ni_flattening:
    # Arguments:
    # rdi = n (number of cells)
    # rsi = q (pointer to primitive state array)
    # rdx = flat (pointer to output flattening coefficients)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    
    movsd .LC0(%rip), %xmm15    # 0.85
    movsd .LC1(%rip), %xmm14    # 0.10
    movsd .LC2(%rip), %xmm13    # 0.75
    movsd .LC3(%rip), %xmm12    # 0.50
    movsd .LC4(%rip), %xmm11    # 1.0
    movsd .LC5(%rip), %xmm10    # 0.0
    movsd .LC6(%rip), %xmm9     # 1e-99
    
    xor %r8, %r8                # i = 0
    
.loop:
    cmp %r8, %rdi
    jle .done
    
    # Offsets: q[7*(j+2)+v]
    # For cell j, offset is (j+2)*56 + v*8
    # Cell i-2: (i)*56
    # Cell i-1: (i+1)*56
    # Cell i:   (i+2)*56
    # Cell i+1: (i+3)*56
    # Cell i+2: (i+4)*56
    
    mov %r8, %rax
    mov $56, %rcx
    imul %rcx, %rax             # rax = i*56
    
    # Pressure (element 4, offset 32):
    movsd 32(%rsi,%rax,1), %xmm0    # p[i-2]
    movsd 88(%rsi,%rax,1), %xmm1    # p[i-1]
    movsd 144(%rsi,%rax,1), %xmm2   # p[i]
    movsd 200(%rsi,%rax,1), %xmm3   # p[i+1]
    movsd 256(%rsi,%rax,1), %xmm4   # p[i+2]
    
    # gamma (element 5, offset 40)
    movsd 152(%rsi,%rax,1), %xmm5   # gamma[i] at (i+2)*56+40
    
    # vx (element 1, offset 8)
    movsd 64(%rsi,%rax,1), %xmm6    # vx[i] at (i+1)*56+8
    movsd 120(%rsi,%rax,1), %xmm7   # vx[i+1] at (i+2)*56+8
    
    # d = |p[i+1] - p[i-1]|
    subsd %xmm1, %xmm3
    movsd %xmm3, %xmm8
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm8
    jae .d_positive
    # d is negative, negate it
    movsd .LC7(%rip), %xmm1
    mulsd %xmm1, %xmm8
.d_positive:
    movsd %xmm8, %xmm3             # xmm3 = d
    
    # d2 = |p[i+2] - p[i-2]|
    subsd %xmm0, %xmm4
    movsd %xmm4, %xmm8
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm8
    jae .d2_positive
    # d2 is negative, negate it
    movsd .LC7(%rip), %xmm1
    mulsd %xmm1, %xmm8
.d2_positive:
    
    # b = d / max(d2, 1e-99)
    comisd %xmm9, %xmm8
    jae .d2_large
    movsd %xmm9, %xmm8
.d2_large:
    movsd %xmm3, %xmm0
    divsd %xmm8, %xmm0             # xmm0 = b
    
    # z = d / (gamma * p[i])
    movsd %xmm5, %xmm1
    mulsd %xmm2, %xmm1
    movsd %xmm3, %xmm2
    divsd %xmm1, %xmm2             # xmm2 = z
    
    # Check vx[i+1] < vx[i]
    comisd %xmm6, %xmm7
    jae .flat_one
    
    # expr1 = max(0, min(1, (0.85 - b) / 0.10))
    movsd %xmm15, %xmm1            # xmm1 = 0.85
    subsd %xmm0, %xmm1             # xmm1 = 0.85 - b
    divsd %xmm14, %xmm1            # xmm1 = (0.85 - b) / 0.10
    
    # clamp to [0, 1]
    xorpd %xmm4, %xmm4
    comisd %xmm4, %xmm1
    jae .e1_not_neg
    movsd %xmm4, %xmm1
.e1_not_neg:
    comisd %xmm11, %xmm1
    jbe .e1_clamped
    movsd %xmm11, %xmm1
.e1_clamped:
    # xmm1 = expr1
    
    # expr2 = min(1, (0.75 - z) / 0.50) -- can be negative
    movsd %xmm13, %xmm4            # xmm4 = 0.75
    subsd %xmm2, %xmm4             # xmm4 = 0.75 - z
    divsd %xmm12, %xmm4            # xmm4 = (0.75 - z) / 0.50
    
    # cap at 1
    comisd %xmm11, %xmm4
    jbe .e2_capped
    movsd %xmm11, %xmm4
.e2_capped:
    # xmm4 = expr2
    
    # result = max(expr1, expr2)
    comisd %xmm4, %xmm1
    jae .use_e1
    movsd %xmm4, %xmm1
.use_e1:
    
    # cap at 1
    comisd %xmm11, %xmm1
    jbe .final_capped
    movsd %xmm11, %xmm1
.final_capped:
    jmp .store
    
.flat_one:
    movsd %xmm11, %xmm1
    
.store:
    mov %r8, %rax
    imul $8, %rax
    movsd %xmm1, (%rdx,%rax,1)
    
    inc %r8
    jmp .loop
    
.done:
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
.LC5: .double 0.0
.LC6: .double 1e-99
.LC7: .double -1.0
