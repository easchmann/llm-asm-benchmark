.globl syrk
syrk:
    # rdi = n
    # rsi = m
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = C
    # rcx = A
    
    push %rbp
    mov %rsp, %rbp
    
    # Outer loop: i from 0 to n-1
    xor %r8, %r8
    
.loop_i:
    cmp %rdi, %r8
    jge .done
    
    # Inner loop: j from 0 to i
    xor %r9, %r9
    
.loop_j:
    cmp %r8, %r9
    jg .next_i
    
    # Innermost loop: accumulate sum of A[i][k] * A[j][k]
    pxor %xmm2, %xmm2
    xor %r10, %r10
    
.loop_k:
    cmp %rsi, %r10
    jge .apply_update
    
    # Load A[i][k] at address A + (i*m + k)*8
    mov %r8, %r11
    imul %rsi, %r11
    add %r10, %r11
    movsd (%rcx, %r11, 8), %xmm3
    
    # Load A[j][k] at address A + (j*m + k)*8
    mov %r9, %r11
    imul %rsi, %r11
    add %r10, %r11
    movsd (%rcx, %r11, 8), %xmm4
    
    # Accumulate product
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r10
    jmp .loop_k
    
.apply_update:
    # Compute C[i][j] address: C + (i*n + j)*8
    mov %r8, %r11
    imul %rdi, %r11
    add %r9, %r11
    
    # Load C[i][j]
    movsd (%rdx, %r11, 8), %xmm3
    
    # Compute C[i][j] = beta*C[i][j] + alpha*sum
    mulsd %xmm1, %xmm3
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm3
    
    # Store updated C[i][j]
    movsd %xmm3, (%rdx, %r11, 8)
    
    inc %r9
    jmp .loop_j
    
.next_i:
    inc %r8
    jmp .loop_i
    
.done:
    pop %rbp
    ret
