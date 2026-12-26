.globl trmv
trmv:
    # void trmv(long n, const double *L, const double *x, double *y)
    # 
    # Computes: y[i] = sum_{j=0}^{i} L[i][j] * x[j]
    # 
    # L is stored row-major: L[i][j] is at index i*n + j
    # Only the lower triangle is valid (j <= i)
    # 
    # Arguments (System V AMD64 ABI):
    # rdi = n (matrix dimension)
    # rsi = L (lower triangular matrix, row-major)
    # rdx = x (input vector)
    # rcx = y (output vector)
    
    xor %r8, %r8              # i = 0
    
.row_loop:
    cmp %rdi, %r8             # if i >= n, done
    jge .return
    
    # Calculate the byte address of &L[i*n]
    mov %r8, %r9              # r9 = i
    imul %rdi, %r9            # r9 = i * n
    lea (%rsi, %r9, 8), %r11  # r11 = &L[i*n] (byte address)
    
    vxorpd %xmm0, %xmm0, %xmm0  # sum = 0.0
    
    xor %r10, %r10            # j = 0
    
.col_loop:
    cmp %r10, %r8             # if j > i, exit inner loop
    jl .store_result
    
    # Load L[i*n + j]
    vmovsd (%r11, %r10, 8), %xmm1  # xmm1 = L[i*n + j]
    
    # Load x[j]
    vmovsd (%rdx, %r10, 8), %xmm2  # xmm2 = x[j]
    
    # Multiply and accumulate: sum += L[i][j] * x[j]
    vmulsd %xmm2, %xmm1, %xmm1  # xmm1 = L[i][j] * x[j]
    vaddsd %xmm1, %xmm0, %xmm0  # sum += xmm1
    
    inc %r10                  # j++
    jmp .col_loop
    
.store_result:
    # Store y[i] = sum
    vmovsd %xmm0, (%rcx, %r8, 8)
    
    inc %r8                   # i++
    jmp .row_loop
    
.return:
    ret
