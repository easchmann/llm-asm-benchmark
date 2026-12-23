.globl trmm
.text
trmm:
    # Arguments:
    # rdi = m
    # rsi = n
    # xmm0 = alpha
    # rdx = A
    # rcx = B
    
    # Register allocation:
    # r8 = i (outer loop counter)
    # r9 = j (middle loop counter)
    # r10 = k (inner loop counter)
    # r11 = temporary for offset calculation
    # rax = temporary for offset calculation
    # xmm0 = alpha (preserved)
    # xmm1 = B[i,j] (accumulator)
    # xmm2 = A[k,i]
    # xmm3 = B[k,j]
    
    xor %r8, %r8        # i = 0
    
.Louter:
    cmp %rdi, %r8       # if i >= m
    jge .Lend           # break
    
    xor %r9, %r9        # j = 0
    
.Lmiddle:
    cmp %rsi, %r9       # if j >= n
    jge .Lnext_i        # break
    
    # Compute offset of B[i, j] = i*n + j
    mov %r8, %rax
    imul %rsi, %rax
    add %r9, %rax
    
    # Load B[i, j]
    movsd (%rcx, %rax, 8), %xmm1
    
    # k = i + 1
    mov %r8, %r10
    inc %r10
    
.Linner:
    cmp %rdi, %r10      # if k >= m
    jge .Linner_end     # break
    
    # Compute offset of A[k, i] = k*m + i
    mov %r10, %r11
    imul %rdi, %r11
    add %r8, %r11
    
    # Compute offset of B[k, j] = k*n + j
    mov %r10, %rax
    imul %rsi, %rax
    add %r9, %rax
    
    # Load A[k, i]
    movsd (%rdx, %r11, 8), %xmm2
    
    # Load B[k, j]
    movsd (%rcx, %rax, 8), %xmm3
    
    # Multiply and accumulate: B[i,j] += A[k,i] * B[k,j]
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    
    inc %r10
    jmp .Linner
    
.Linner_end:
    # Multiply B[i, j] by alpha
    mulsd %xmm0, %xmm1
    
    # Compute offset of B[i, j] again for storing
    mov %r8, %rax
    imul %rsi, %rax
    add %r9, %rax
    
    # Store result back to B[i, j]
    movsd %xmm1, (%rcx, %rax, 8)
    
    inc %r9
    jmp .Lmiddle
    
.Lnext_i:
    inc %r8
    jmp .Louter
    
.Lend:
    ret
