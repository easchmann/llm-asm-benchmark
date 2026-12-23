.globl syrk

syrk:
    # rdi = n
    # rsi = m
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = C
    # rcx = A
    
    push %r12
    
    xor %r8, %r8        # i = 0
    
.loop_i:
    cmp %rdi, %r8
    jge .done
    
    xor %r9, %r9        # j = 0
    
.loop_j:
    cmp %r8, %r9
    jg .next_i
    
    # r10 = address of A[i][0] = rcx + i*m*8
    mov %r8, %r10
    imul %rsi, %r10
    shl $3, %r10
    add %rcx, %r10
    
    # r11 = address of A[j][0] = rcx + j*m*8
    mov %r9, %r11
    imul %rsi, %r11
    shl $3, %r11
    add %rcx, %r11
    
    xorpd %xmm2, %xmm2    # sum = 0
    
    xor %r12, %r12        # k = 0
    
.loop_k:
    cmp %rsi, %r12
    jge .end_loop_k
    
    movsd (%r10, %r12, 8), %xmm3
    movsd (%r11, %r12, 8), %xmm4
    vfmadd231sd %xmm4, %xmm3, %xmm2
    
    inc %r12
    jmp .loop_k
    
.end_loop_k:
    # r10 = address of C[i][j] = rdx + (i*n+j)*8
    mov %r8, %r10
    imul %rdi, %r10
    add %r9, %r10
    shl $3, %r10
    add %rdx, %r10
    
    movsd (%r10), %xmm3
    mulsd %xmm0, %xmm2
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r10)
    
    inc %r9
    jmp .loop_j
    
.next_i:
    inc %r8
    jmp .loop_i
    
.done:
    pop %r12
    ret
