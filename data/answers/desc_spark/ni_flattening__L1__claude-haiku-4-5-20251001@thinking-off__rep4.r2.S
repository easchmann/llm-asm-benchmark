.globl ni_flattening
.p2align 4
ni_flattening:
    # rdi = n
    # rsi = q (pointer to primitive state)
    # rdx = flat (output array)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    test %rdi, %rdi
    jle .ni_done
    
    mov %rdi, %r12        # r12 = n
    mov %rsi, %r13        # r13 = q
    mov %rdx, %r14        # r14 = flat
    xor %r15, %r15        # r15 = i (loop counter)
    
.ni_loop:
    cmp %r15, %r12
    jle .ni_done
    
    # Calculate base offset: q + 56*(i+2) = q + 56*i + 112
    mov %r15, %rax
    imul $56, %rax
    add $112, %rax
    lea (%r13,%rax), %rbx  # rbx = q + 56*(i+2)
    
    # Load pressures (offset 4*8 = 32 bytes within cell)
    movsd -112(%rbx), %xmm0       # p[i-2]
    movsd -56(%rbx), %xmm1        # p[i-1]
    movsd 0(%rbx), %xmm2          # p[i]
    movsd 56(%rbx), %xmm3         # p[i+1]
    movsd 112(%rbx), %xmm4        # p[i+2]
    
    # Actually offsets within cell structure for pressure: 32 bytes
    movsd 32-112(%rbx), %xmm0     # p[i-2]
    movsd 32-56(%rbx), %xmm1      # p[i-1]
    movsd 32+0(%rbx), %xmm2       # p[i]
    movsd 32+56(%rbx), %xmm3      # p[i+1]
    movsd 32+112(%rbx), %xmm4     # p[i+2]
    
    # Load velocities (offset 1*8 = 8 bytes within cell)
    movsd 8-56(%rbx), %xmm5       # u[i-1]
    movsd 8+0(%rbx), %xmm6        # u[i]
    movsd 8+56(%rbx), %xmm7       # u[i+1]
    
    # Load gamma (offset 5*8 = 40 bytes within cell)
    movsd 40+0(%rbx), %xmm8       # gamma[i]
    
    # d1 = |p[i+1] - p[i-1]|
    movsd %xmm3, %xmm9            # xmm9 = p[i+1]
    subsd %xmm1, %xmm9            # xmm9 = p[i+1] - p[i-1]
    andpd .LC_ABS_MASK(%rip), %xmm9 # xmm9 = |p[i+1] - p[i-1]| (d1)
    
    # d2 = |p[i+2] - p[i-2]|
    movsd %xmm4, %xmm10           # xmm10 = p[i+2]
    subsd %xmm0, %xmm10           # xmm10 = p[i+2] - p[i-2]
    andpd .LC_ABS_MASK(%rip), %xmm10 # xmm10 = |p[i+2] - p[i-2]| (d2)
    
    # b = d1 / max(d2, 1e-99)
    movsd .LC_1e99(%rip), %xmm11
    maxsd %xmm11, %xmm10          # xmm10 = max(d2, 1e-99)
    movsd %xmm9, %xmm11           # xmm11 = d1
    divsd %xmm10, %xmm11          # xmm11 = b
    
    # z = d1 / (gamma[i] * p[i])
    movsd %xmm8, %xmm10           # xmm10 = gamma[i]
    mulsd %xmm2, %xmm10           # xmm10 = gamma[i] * p[i]
    movsd %xmm9, %xmm12           # xmm12 = d1
    divsd %xmm10, %xmm12          # xmm12 = z
    
    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd .LC_085(%rip), %xmm10   # xmm10 = 0.85
    subsd %xmm11, %xmm10          # xmm10 = 0.85 - b
    movsd .LC_010(%rip), %xmm13
    divsd %xmm13, %xmm10          # xmm10 = (0.85 - b) / 0.10
    movsd .LC_1(%rip), %xmm13
    minsd %xmm13, %xmm10          # xmm10 = min(1, ...)
    movsd .LC_0(%rip), %xmm13
    maxsd %xmm13, %xmm10          # xmm10 = max(0, ...) (a)
    
    # f = 1.0
    movsd .LC_1(%rip), %xmm13     # xmm13 = f = 1.0
    
    # Check if u[i+1] < u[i]
    comisd %xmm6, %xmm7           # compare u[i+1] and u[i]
    jae .ni_store                 # if u[i+1] >= u[i], skip
    
    # f = max(a, min(1, (0.75 - z) / 0.50))
    movsd .LC_075(%rip), %xmm14   # xmm14 = 0.75
    subsd %xmm12, %xmm14          # xmm14 = 0.75 - z
    movsd .LC_050(%rip), %xmm0
    divsd %xmm0, %xmm14           # xmm14 = (0.75 - z) / 0.50
    movsd .LC_1(%rip), %xmm0
    minsd %xmm0, %xmm14           # xmm14 = min(1, ...)
    maxsd %xmm10, %xmm14          # xmm14 = max(a, ...)
    movsd %xmm14, %xmm13          # xmm13 = f
    
.ni_store:
    # flat[i] = min(1, f)
    movsd .LC_1(%rip), %xmm0
    minsd %xmm0, %xmm13           # xmm13 = min(1, f)
    movsd %xmm13, (%r14,%r15,8)   # flat[i] = xmm13
    
    inc %r15
    jmp .ni_loop
    
.ni_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.LC_0:        .double 0.0
.LC_1:        .double 1.0
.LC_010:      .double 0.10
.LC_050:      .double 0.50
.LC_075:      .double 0.75
.LC_085:      .double 0.85
.LC_1e99:     .double 1e-99
.LC_ABS_MASK: .quad 0x7fffffffffffffff
              .quad 0x0
