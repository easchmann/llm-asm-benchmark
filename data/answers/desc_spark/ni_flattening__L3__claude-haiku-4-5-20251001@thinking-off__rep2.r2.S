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
    
    # Calculate cell indices in the q array
    # Cell (i-1) is at index (i-1+2) = (i+1)
    # Cell (i+1) is at index (i+1+2) = (i+3)
    # Cell (i-2) is at index (i-2+2) = (i)
    # Cell (i+2) is at index (i+2+2) = (i+4)
    # Cell (i) is at index (i+2)
    
    # Load p[i-1] at q[7*(i+1)+4]
    movq %r15, %rax
    addq $1, %rax
    imulq $7, %rax
    addq $4, %rax
    movsd (%r13, %rax, 8), %xmm0  # p[i-1]
    
    # Load p[i+1] at q[7*(i+3)+4]
    movq %r15, %rax
    addq $3, %rax
    imulq $7, %rax
    addq $4, %rax
    movsd (%r13, %rax, 8), %xmm1  # p[i+1]
    
    # d = |p[i+1] - p[i-1]|
    subsd %xmm0, %xmm1
    movapd %xmm1, %xmm2
    xorpd %xmm0, %xmm0
    cmpltsd %xmm2, %xmm0
    movsd .minus_one(%rip), %xmm3
    andpd %xmm3, %xmm0
    addsd %xmm0, %xmm2     # xmm2 = d (absolute value)
    
    # Load p[i-2] at q[7*i+4]
    movq %r15, %rax
    imulq $7, %rax
    addq $4, %rax
    movsd (%r13, %rax, 8), %xmm0  # p[i-2]
    
    # Load p[i+2] at q[7*(i+4)+4]
    movq %r15, %rax
    addq $4, %rax
    imulq $7, %rax
    addq $4, %rax
    movsd (%r13, %rax, 8), %xmm1  # p[i+2]
    
    # |p[i+2] - p[i-2]|
    subsd %xmm0, %xmm1
    movapd %xmm1, %xmm3
    xorpd %xmm0, %xmm0
    cmpltsd %xmm3, %xmm0
    movsd .minus_one(%rip), %xmm4
    andpd %xmm4, %xmm0
    addsd %xmm0, %xmm3     # xmm3 = |p[i+2] - p[i-2]|
    
    # b = d / max(|p[i+2] - p[i-2]|, 1e-99)
    movsd .epsilon(%rip), %xmm0
    maxsd %xmm0, %xmm3
    movapd %xmm2, %xmm4
    divsd %xmm3, %xmm4    # xmm4 = b
    
    # Load p[i] at q[7*(i+2)+4]
    movq %r15, %rax
    addq $2, %rax
    imulq $7, %rax
    addq $4, %rax
    movsd (%r13, %rax, 8), %xmm0  # p[i]
    
    # Load gamma[i] at q[7*(i+2)+5]
    movq %r15, %rax
    addq $2, %rax
    imulq $7, %rax
    addq $5, %rax
    movsd (%r13, %rax, 8), %xmm1  # gamma[i]
    
    # z = d / (gamma[i] * p[i])
    mulsd %xmm0, %xmm1
    movapd %xmm2, %xmm5
    divsd %xmm1, %xmm5    # xmm5 = z
    
    # Load vx[i-1] at q[7*(i+1)+1]
    movq %r15, %rax
    addq $1, %rax
    imulq $7, %rax
    addq $1, %rax
    movsd (%r13, %rax, 8), %xmm0   # vx[i-1]
    
    # Load vx[i+1] at q[7*(i+3)+1]
    movq %r15, %rax
    addq $3, %rax
    imulq $7, %rax
    addq $1, %rax
    movsd (%r13, %rax, 8), %xmm1   # vx[i+1]
    
    # Check vx[i+1] < vx[i] (note: vx[i] is vx[i-1] loaded before? NO!)
    # We need vx[i], not vx[i-1]
    # Load vx[i] at q[7*(i+2)+1]
    movq %r15, %rax
    addq $2, %rax
    imulq $7, %rax
    addq $1, %rax
    movsd (%r13, %rax, 8), %xmm0   # vx[i]
    
    # Check vx[i+1] < vx[i]
    cmpltsd %xmm0, %xmm1
    movq %xmm1, %rax
    testq %rax, %rax
    jz .else_branch
    
    # Then branch: compute flattening
    # term1 = max(0, min(1, (0.85 - b) / 0.10))
    movsd .c085(%rip), %xmm0
    subsd %xmm4, %xmm0
    movsd .c010(%rip), %xmm1
    divsd %xmm1, %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    movsd .c_1(%rip), %xmm1
    minsd %xmm1, %xmm0
    
    # term2 = min(1, (0.75 - z) / 0.50)
    movsd .c075(%rip), %xmm1
    subsd %xmm5, %xmm1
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
.minus_one:
    .double -1.0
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
