.globl bicg

bicg:
    push rbx
    push r12
    push r13
    
    mov r12, rdi          # r12 = m
    mov r13, rsi          # r13 = n
    mov rax, [rsp + 32]   # rax = r
    
    # Compute q = A * p
    xor r10, r10          # i = 0
    
.loop_q:
    cmp r10, r13
    jge .done_q
    
    mov rbx, r10
    imul rbx, r12
    lea rbx, [rdx + rbx*8]  # rbx = &A[i*m]
    
    xorpd xmm0, xmm0
    xor r11, r11          # j = 0
    
    # Process 2 elements at a time
    mov r14, r12
    shr r14, 1            # r14 = m / 2
    
.loop_q_vec:
    cmp r11, r14
    jge .loop_q_remainder
    
    movupd xmm1, [rbx + r11*16]
    movupd xmm2, [r9 + r11*16]
    mulpd xmm1, xmm2
    addpd xmm0, xmm1
    
    inc r11
    jmp .loop_q_vec
    
.loop_q_remainder:
    mov r11, r14
    shl r11, 1            # r11 = (m / 2) * 2
    
.loop_q_scalar:
    cmp r11, r12
    jge .store_q
    
    movsd xmm1, [rbx + r11*8]
    movsd xmm2, [r9 + r11*8]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r11
    jmp .loop_q_scalar
    
.store_q:
    # Horizontal sum: xmm0[0] += xmm0[1]
    movapd xmm1, xmm0
    unpckhpd xmm1, xmm1
    addsd xmm0, xmm1
    
    movsd [r8 + r10*8], xmm0
    inc r10
    jmp .loop_q
    
.done_q:
    # Compute s = A^T * r
    xor r10, r10          # j = 0
    
.loop_s:
    cmp r10, r12
    jge .done_s
    
    xorpd xmm0, xmm0
    xor r11, r11          # i = 0
    
.loop_s_inner:
    cmp r11, r13
    jge .store_s
    
    mov rbx, r11
    imul rbx, r12
    add rbx, r10
    movsd xmm1, [rdx + rbx*8]
    movsd xmm2, [rax + r11*8]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r11
    jmp .loop_s_inner
    
.store_s:
    movsd [rcx + r10*8], xmm0
    inc r10
    jmp .loop_s
    
.done_s:
    pop r13
    pop r12
    pop rbx
    ret
