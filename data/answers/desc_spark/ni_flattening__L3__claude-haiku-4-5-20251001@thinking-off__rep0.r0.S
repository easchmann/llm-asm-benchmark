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
    # Cell i-2: (i-2+2)*56 = i*56
    # Cell i-1: (i-1+2)*56 = (i+1)*56
    # Cell i:   (i+2)*56 = (i+2)*56
    # Cell i+1: (i+1+2)*56 = (i+3)*56
    # Cell i+2: (i+2+2)*56 = (i+4)*56
    
    mov %r8, %rax
    lea (%rax,%rax,2), %rax     # rax = 3*i
    lea (%rax,%rax,1), %rax     # rax = 4*i
    imul $56, %rax              # rax = i*224 ... wait wrong
    
    # Let me recalculate:
    mov %r8, %rax
    mov $56, %rcx
    imul %rcx, %rax             # rax = i*56
    
    # Pressure offsets (pressure is element 4, so offset 32):
    # p[i-2] at q[i*56 + 32]
    # p[i-1] at q[(i+1)*56 + 32] = q[i*56 + 88]
    # p[i]   at q[(i+2)*56 + 32] = q[i*56 + 144]
    # p[i+1] at q[(i+3)*56 + 32] = q[i*56 + 200]
    # p[i+2] at q[(i+4)*56 + 32] = q[i*56 + 256]
    
    movsd 32(%rsi,%rax,1), %xmm0    # p[i-2]
    movsd 88(%rsi,%rax,1), %xmm1    # p[i-1]
    movsd 144(%rsi,%rax,1), %xmm2   # p[i]
    movsd 200(%rsi,%rax,1), %xmm3   # p[i+1]
    movsd 256(%rsi,%rax,1), %xmm4   # p[i+2]
    
    # gamma is element 5, offset 40
    movsd 152(%rsi,%rax,1), %xmm5   # gamma[i] at (i+2)*56+40
    
    # vx is element 1, offset 8
    movsd 64(%rsi,%rax,1), %xmm6    # vx[i] at (i+2)*56+8
    movsd 120(%rsi,%rax,1), %xmm7   # vx[i+1] at (i+3)*56+8
    
    # d = |p[i+1] - p[i-1]|
    movsd %xmm3, %xmm8
    subsd %xmm1, %xmm8
    movsd %xmm8, %xmm3
    comisd %xmm10, %xmm3
    jae .d_ok
    negsd %xmm3
.d_ok:
    
    # d2 = |p[i+2] - p[i-2]|
    movsd %xmm4, %xmm8
    subsd %xmm0, %xmm8
    comisd %xmm10, %xmm8
    jae .d2_ok
    negsd %xmm8
.d2_ok:
    
    # b = d / max(d2, 1e-99)
    comisd %xmm9, %xmm8
    jae .d2_large
    movsd %xmm9, %xmm8
.d2_large:
    movsd %xmm3, %xmm0
    divsd %xmm8, %xmm0             # b
    
    # z = d / (gamma * p[i])
    movsd %xmm5, %xmm1
    mulsd %xmm2, %xmm1
    movsd %xmm3, %xmm2
    divsd %xmm1, %xmm2             # z
    
    # Check vx[i+1] < vx[i]
    comisd %xmm6, %xmm7
    jge .flat_one
    
    # expr1 = max(0, min(1, (0.85 - b) / 0.10))
    movsd %xmm15, %xmm1
    subsd %xmm0, %xmm1
    divsd %xmm14, %xmm1
    
    comisd %xmm10, %xmm1
    jae .e1_min
    movsd %xmm10, %xmm1
.e1_min:
    comisd %xmm11, %xmm1
    jbe .e1_ok
    movsd %xmm11, %xmm1
.e1_ok:
    
    # expr2 = min(1, (0.75 - z) / 0.50)
    movsd %xmm13, %xmm4
    subsd %xmm2, %xmm4
    divsd %xmm12, %xmm4
    
    comisd %xmm11, %xmm4
    jbe .e2_ok
    movsd %xmm11, %xmm4
.e2_ok:
    
    # result = min(1, max(expr1, expr2))
    comisd %xmm4, %xmm1
    jae .use_e1
    movsd %xmm4, %xmm1
.use_e1:
    
    comisd %xmm11, %xmm1
    jbe .store
    movsd %xmm11, %xmm1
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
