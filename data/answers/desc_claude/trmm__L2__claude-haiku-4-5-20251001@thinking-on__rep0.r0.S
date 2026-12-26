.globl trmm

trmm:
    # Arguments (System V x86-64 calling convention):
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    
    # Save callee-saved register
    push %r12
    
    # Copy arguments to registers
    mov %rdi, %r8           # r8 = m
    mov %rsi, %r9           # r9 = n
    movsd %xmm0, %xmm1      # xmm1 = alpha
    
    # Early exit if m <= 0 or n <= 0
    test %r8, %r8
    jle .return
    test %r9, %r9
    jle .return
    
    # Outer loop: for each column j
    xor %r11, %r11          # r11 = j = 0
    
.loop_j:
    cmp %r9, %r11
    jge .return
    
    # Middle loop: for each row i
    xor %r10, %r10          # r10 = i = 0
    
.loop_i:
    cmp %r8, %r10
    jge .next_j
    
    # Load B[i*n + j] and multiply by alpha
    mov %r10, %rax
    imul %r9, %rax
    add %r11, %rax
    movsd (%rcx, %rax, 8), %xmm2
    mulsd %xmm1, %xmm2
    
    # Inner loop: accumulate sum over k
    mov %r10, %r12
    inc %r12                # r12 = k = i + 1
    
.loop_k:
    cmp %r8, %r12
    jge .end_k
    
    # Load A[k*m + i]
    mov %r12, %rax
    imul %r8, %rax
    add %r10, %rax
    movsd (%rdx, %rax, 8), %xmm3
    
    # Load B[k*n + j]
    mov %r12, %rax
    imul %r9, %rax
    add %r11, %rax
    movsd (%rcx, %rax, 8), %xmm4
    
    # Compute alpha * A[k*m + i] * B[k*n + j] and add to xmm2
    mulsd %xmm4, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r12
    jmp .loop_k
    
.end_k:
    # Store result back to B[i*n + j]
    mov %r10, %rax
    imul %r9, %rax
    add %r11, %rax
    movsd %xmm2, (%rcx, %rax, 8)
    
    inc %r10
    jmp .loop_i
    
.next_j:
    inc %r11
    jmp .loop_j
    
.return:
    pop %r12
    ret
