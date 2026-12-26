.globl syrk

syrk:
    # Arguments (System V AMD64 ABI):
    # rdi = n, rsi = m
    # xmm0 = alpha, xmm1 = beta
    # rdx = C (n x n matrix), rcx = A (n x m matrix)
    
    push %r12           # Save callee-saved register
    
    xor %r8d, %r8d      # i = 0
    
.L_i:
    cmp %rdi, %r8       # while i < n
    jge .L_done
    
    xor %r9d, %r9d      # j = 0
    
.L_j:
    cmp %r8, %r9        # while j <= i
    jg .L_i_next
    
    # Compute dot product: A[i,:] · A[j,:]
    mov %r8, %rax
    imul %rsi, %rax     # rax = i*m (offset for row i of A)
    mov %r9, %r10
    imul %rsi, %r10     # r10 = j*m (offset for row j of A)
    
    xorpd %xmm2, %xmm2  # xmm2 = dot product accumulator
    xor %r11d, %r11d    # k = 0
    
.L_k:
    cmp %rsi, %r11      # while k < m
    jge .L_k_done
    
    # Load A[i*m + k]
    mov %rax, %r12
    add %r11, %r12      # r12 = i*m + k
    movsd (%rcx, %r12, 8), %xmm3
    
    # Load A[j*m + k]
    mov %r10, %r12
    add %r11, %r12      # r12 = j*m + k
    movsd (%rcx, %r12, 8), %xmm4
    
    # Accumulate: sum += A[i,k] * A[j,k]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r11
    jmp .L_k
    
.L_k_done:
    # Compute C[i*n + j] address
    mov %r8, %rax
    imul %rdi, %rax     # rax = i*n
    add %r9, %rax       # rax = i*n + j
    
    # C[i,j] = beta * C[i,j] + alpha * dot_product
    movsd (%rdx, %rax, 8), %xmm3
    mulsd %xmm1, %xmm3  # xmm3 = beta * C[i,j]
    
    movapd %xmm2, %xmm4
    mulsd %xmm0, %xmm4  # xmm4 = alpha * dot_product
    
    addsd %xmm4, %xmm3
    movsd %xmm3, (%rdx, %rax, 8)
    
    inc %r9
    jmp .L_j
    
.L_i_next:
    inc %r8
    jmp .L_i
    
.L_done:
    pop %r12
    ret
