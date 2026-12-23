.globl ni_flattening
.section .text
ni_flattening:
    # Arguments: rdi=n, rsi=q, rdx=flat
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 8
    
    test rdi, rdi
    jle .done
    
    mov r12, rdi        # r12 = n
    mov r13, rsi        # r13 = q
    mov r14, rdx        # r14 = flat
    
    xor r15, r15        # r15 = i
    
.loop_cells:
    cmp r15, r12
    jge .done
    
    # Load p[i-1], p[i+1]
    mov rax, r15
    sub rax, 1
    add rax, 2
    imul rax, 7
    movsd xmm0, [r13 + rax*8 + 32]  # p[i-1]
    
    mov rax, r15
    add rax, 1
    add rax, 2
    imul rax, 7
    movsd xmm1, [r13 + rax*8 + 32]  # p[i+1]
    
    # d = |p[i+1] - p[i-1]|
    subsd xmm1, xmm0
    movsd xmm2, xmm1
    movapd xmm3, xmm1
    xorpd xmm1, xmm1
    cmpltsd xmm1, xmm3
    movsd xmm4, [rip + .minus_zero]
    andpd xmm1, xmm4
    xorpd xmm2, xmm1    # xmm2 = d
    
    # Load p[i-2], p[i+2]
    mov rax, r15
    sub rax, 2
    add rax, 2
    imul rax, 7
    movsd xmm0, [r13 + rax*8 + 32]
    
    mov rax, r15
    add rax, 2
    add rax, 2
    imul rax, 7
    movsd xmm1, [r13 + rax*8 + 32]
    
    subsd xmm1, xmm0
    movsd xmm3, xmm1
    xorpd xmm1, xmm1
    cmpltsd xmm1, xmm3
    movsd xmm4, [rip + .minus_zero]
    andpd xmm1, xmm4
    xorpd xmm3, xmm1    # xmm3 = |p[i+2] - p[i-2]|
    
    # b = d / max(|p[i+2] - p[i-2]|, 1e-99)
    movsd xmm4, [rip + .epsilon]
    maxsd xmm3, xmm4
    movsd xmm5, xmm2
    divsd xmm5, xmm3    # xmm5 = b
    
    # Load p[i], gamma[i]
    mov rax, r15
    add rax, 2
    imul rax, 7
    movsd xmm0, [r13 + rax*8 + 32]  # p[i]
    movsd xmm1, [r13 + rax*8 + 40]  # gamma[i]
    
    # z = d / (gamma[i] * p[i])
    mulsd xmm1, xmm0
    movsd xmm6, xmm2
    divsd xmm6, xmm1    # xmm6 = z
    
    # Load vx[i-1], vx[i+1]
    mov rax, r15
    sub rax, 1
    add rax, 2
    imul rax, 7
    movsd xmm0, [r13 + rax*8 + 8]   # vx[i-1]
    
    mov rax, r15
    add rax, 1
    add rax, 2
    imul rax, 7
    movsd xmm1, [r13 + rax*8 + 8]   # vx[i+1]
    
    # Check vx[i+1] < vx[i]
    movsd xmm3, xmm1
    cmpltsd xmm3, xmm0
    movq rax, xmm3
    test rax, rax
    jz .else_branch
    
    # Then branch: compute flattening
    # term1 = max(0, min(1, (0.85 - b) / 0.10))
    movsd xmm0, [rip + .c085]
    subsd xmm0, xmm5
    movsd xmm1, [rip + .c010]
    divsd xmm0, xmm1
    xorpd xmm1, xmm1
    maxsd xmm0, xmm1
    movsd xmm1, [rip + .c_1]
    minsd xmm0, xmm1
    
    # term2 = min(1, (0.75 - z) / 0.50)
    movsd xmm1, [rip + .c075]
    subsd xmm1, xmm6
    movsd xmm2, [rip + .c050]
    divsd xmm1, xmm2
    movsd xmm2, [rip + .c_1]
    minsd xmm1, xmm2
    
    # result = min(1, max(term1, term2))
    maxsd xmm0, xmm1
    movsd xmm1, [rip + .c_1]
    minsd xmm0, xmm1
    
    movsd [r14 + r15*8], xmm0
    jmp .next_cell
    
.else_branch:
    # flat[i] = 1.0
    movsd xmm0, [rip + .c_1]
    movsd [r14 + r15*8], xmm0
    
.next_cell:
    inc r15
    jmp .loop_cells
    
.done:
    add rsp, 8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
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
