.globl ni_flattening
.section .text
ni_flattening:
    # Arguments: rdi=n, rsi=q, rdx=flat
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp
    
    testq %rdi, %rdi
    jle .done
    
    movq %rdi, %r12        # r12 = n
    movq %rsi, %r13        # r13 = q
    movq %rdx, %r14        # r14 = flat
    
    xorq %r15, %r15        # r15 = i
    
.loop_cells:
    cmpq %r12, %r15
    jge .done
    
    # Load p[i-1], p[i+1]
    movq %r15, %rax
    subq $1, %rax
    addq $2, %rax
    imulq $7, %rax
    movsd (%r13, %rax, 8), %xmm0  # p[i-1] at offset 4*8=32
    
    movq %r15, %rax
    addq $1, %rax
    addq $2, %rax
    imulq $7, %rax
    movsd (%r13, %rax, 8), %xmm1  # p[i+1]
    
    # d = |p[i+1] - p[i-1]|
    subsd %xmm0, %xmm1
    movsd %xmm1, %xmm2
    movapd %xmm1, %xmm3
    xorpd %xmm1, %xmm1
    cmpltsd %xmm3, %xmm1
    movsd .minus_zero(%rip), %xmm4
    andpd %xmm4, %xmm1
    xorpd %xmm1, %xmm2    # xmm2 = d
    
    # Load p[i-2], p[i+2]
    movq %r15, %rax
    subq $2, %rax
    addq $2, %rax
    imulq $7, %rax
    movsd (%r13, %rax, 8), %xmm0
    
    movq %r15, %rax
    addq $2, %rax
    addq $2, %rax
    imulq $7, %rax
    movsd (%r13, %rax, 8), %xmm1
    
    subsd %xmm0, %xmm1
    movsd %xmm1, %xmm3
    xorpd %xmm1, %xmm1
    cmpltsd %xmm3, %xmm1
    movsd .minus_zero(%rip), %xmm4
    andpd %xmm4, %xmm1
    xorpd %xmm1, %xmm3    # xmm3 = |p[i+2] - p[i-2]|
    
    # b = d / max(|p[i+2] - p[i-2]|, 1e-99)
    movsd .epsilon(%rip), %xmm4
    maxsd %xmm4, %xmm3
    movsd %xmm2, %xmm5
    divsd %xmm3, %xmm5    # xmm5 = b
    
    # Load p[i], gamma[i]
    movq %r15, %rax
    addq $2, %rax
    imulq $7, %rax
    movsd (%r13, %rax, 8), %xmm0  # p[i] at offset 4*8=32
    movsd 8(%r13, %rax, 8), %xmm1  # gamma[i] at offset 5*8=40
    
    # z = d / (gamma[i] * p[i])
    mulsd %xmm0, %xmm1
    movsd %xmm2, %xmm6
    divsd %xmm1, %xmm6    # xmm6 = z
    
    # Load vx[i-1], vx[i+1]
    movq %r15, %rax
    subq $1, %rax
    addq $2, %rax
    imulq $7, %rax
    movsd (%r13, %rax, 8), %xmm0   # vx[i-1] at offset 1*8=8
    
    movq %r15, %rax
    addq $1, %rax
    addq $2, %rax
    imulq $7, %rax
    movsd (%r13, %rax, 8), %xmm1   # vx[i+1]
    
    # Check vx[i+1] < vx[i]
    movsd %xmm1, %xmm3
    cmpltsd %xmm0, %xmm3
    movq %xmm3, %rax
    testq %rax, %rax
    jz .else_branch
    
    # Then branch: compute flattening
    # term1 = max(0, min(1, (0.85 - b) / 0.10))
    movsd .c085(%rip), %xmm0
    subsd %xmm5, %xmm0
    movsd .c010(%rip), %xmm1
    divsd %xmm1, %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    movsd .c_1(%rip), %xmm1
    minsd %xmm1, %xmm0
    
    # term2 = min(1, (0.75 - z) / 0.50)
    movsd .c075(%rip), %xmm1
    subsd %xmm6, %xmm1
    movsd .c050(%rip), %xmm2
    divsd %xmm2, %xmm1
    movsd .c_1(%rip), %xmm2
    minsd %xmm2, %xmm1
    
    # result = min(1, max(term1, term2))
    maxsd %xmm1, %xmm0
    movsd .c_1(%rip), %xmm1
    minsd %xmm1, %xmm0
    
    movsd %xmm0, (%r14, %r15, 8)
    jmp .next_cell
    
.else_branch:
    # flat[i] = 1.0
    movsd .c_1(%rip), %xmm0
    movsd %xmm0, (%r14, %r15, 8)
    
.next_cell:
    incq %r15
    jmp .loop_cells
    
.done:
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
.minus_zero:
    .quad 0x8000000000000000
.epsilon:
    .double 1e-99
.c085:
    .double 0.85
.c010:
    .double 0.10
.c075:
    .double 0.75
.c050:
    .double 0.50
.c_1:
    .double 1.0
