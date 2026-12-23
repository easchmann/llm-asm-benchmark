.globl trmm
.text
trmm:
    # Arguments (System V AMD64 ABI):
    # %rdi = m (size of A, number of rows in B)
    # %rsi = n (number of columns in B)
    # %xmm0 = alpha (scalar multiplier)
    # %rdx = A (pointer to m x m unit lower triangular matrix)
    # %rcx = B (pointer to m x n matrix, input/output)
    
    # Initialize i = 0
    xor %r8, %r8
    
loop_i:
    cmp %rdi, %r8           # while i < m
    jge done_i
    
    # Initialize j = 0
    xor %r9, %r9
    
loop_j:
    cmp %rsi, %r9           # while j < n
    jge done_j
    
    # Compute sum of A[k][i] * B[k][j] for k from i+1 to m-1
    xorpd %xmm1, %xmm1     # sum = 0.0
    
    # Initialize k = i + 1
    mov %r8, %r10
    add $1, %r10
    
loop_k:
    cmp %rdi, %r10          # while k < m
    jge done_k
    
    # Load A[k][i]
    # A[k][i] is at A + (k*m + i)*8
    mov %r10, %rax
    imul %rdi, %rax         # rax = k * m
    add %r8, %rax           # rax = k*m + i
    movsd (%rdx, %rax, 8), %xmm2   # xmm2 = A[k][i]
    
    # Load B[k][j]
    # B[k][j] is at B + (k*n + j)*8
    mov %r10, %rax
    imul %rsi, %rax         # rax = k * n
    add %r9, %rax           # rax = k*n + j
    movsd (%rcx, %rax, 8), %xmm3   # xmm3 = B[k][j]
    
    # sum += A[k][i] * B[k][j]
    mulsd %xmm3, %xmm2      # xmm2 = A[k][i] * B[k][j]
    addsd %xmm2, %xmm1      # xmm1 = sum + xmm2
    
    add $1, %r10            # k++
    jmp loop_k
    
done_k:
    # Load B[i][j]
    # B[i][j] is at B + (i*n + j)*8
    mov %r8, %rax
    imul %rsi, %rax         # rax = i * n
    add %r9, %rax           # rax = i*n + j
    movsd (%rcx, %rax, 8), %xmm2   # xmm2 = B[i][j]
    
    # B[i][j] = alpha * (B[i][j] + sum)
    addsd %xmm1, %xmm2      # xmm2 = B[i][j] + sum
    mulsd %xmm0, %xmm2      # xmm2 = alpha * (B[i][j] + sum)
    
    # Store B[i][j]
    movsd %xmm2, (%rcx, %rax, 8)
    
    add $1, %r9             # j++
    jmp loop_j
    
done_j:
    add $1, %r8             # i++
    jmp loop_i
    
done_i:
    ret
