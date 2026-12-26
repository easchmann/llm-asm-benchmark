    .text
    .globl cholesky
    .type cholesky, @function

// long cholesky(long n, double *A)
// rdi = n
// rsi = A

cholesky:
    // Non-zero n check (n >= 1 by contract)
    test %rdi, %rdi
    jle .Lnot_positive_definite   // if n <= 0 -> error (but n >= 1 by spec)

    // We'll iterate k from 0 to n-1
    xorl %r10d, %r10d             // r10d = k (loop counter, 32-bit index)
    vxorpd %ymm15, %ymm15, %ymm15 // zero vector (used for comparisons)

.Louter_loop:
    // Load A[k*n + k] (diagonal element)
    mov %rdi, %rax                // rax = n
    imul %r10, %rax               // rax = k * n
    lea (%rsi,%rax,8), %rcx       // rcx = &A[k*n]
    movsd (%rcx,%r10,8), %xmm0    // xmm0 = A[k*n + k]

    // Compute sum = A[k*n + k] - sum_{j<k} L[k][j]^2
    // We'll accumulate in xmm1
    vxorpd %xmm1, %xmm1, %xmm1
    testl %r10d, %r10d
    jz .Ldiag_done               // if k == 0, skip inner sum

    xorl %r11d, %r11d            // j = 0
.Ldiag_sum:
    // L[k][j] at A[k*n + j] and L[k][j]^2
    movsd (%rcx,%r11,8), %xmm2   // xmm2 = A[k*n + j]
    vmulsd %xmm2, %xmm2, %xmm2   // xmm2 = L[k][j]^2
    vaddsd %xmm2, %xmm1, %xmm1   // sum += L[k][j]^2
    inc %r11d
    cmp %r10d, %r11d
    jl .Ldiag_sum

.Ldiag_done:
    vsubsd %xmm1, %xmm0, %xmm0   // xmm0 = A[k][k] - sum
    // Check if positive (dt > 0)
    // First check if it's NaN (positive definite fails)
    vucomisd %xmm0, %xmm0        // set flags for comparisons (unordered if NaN)
    jp .Lfail                    // if NaN -> fail

    // Check xmm0 > 0
    vxorpd %xmm7, %xmm7, %xmm7   // zero
    vucomisd %xmm7, %xmm0
    jbe .Lfail                   // if not > 0, fail

    // Compute L[k][k] = sqrt(diag)
    vsqrtsd %xmm0, %xmm0, %xmm0
    movsd %xmm0, (%rcx,%r10,8)   // Store L[k][k]

    // Now compute the elements below the diagonal for column k
    // For i = k+1 to n-1:
    //   L[i][k] = (A[i][k] - sum_{j<k} L[i][j]*L[k][j]) / L[k][k]
    lea 1(%r10), %r11d           // i = k+1
    cmp %rdi, %r11
    jge .Lnext_k                 // if i >= n, done with column

.Louter_i:
    // Compute address of A[i*n + k]
    mov %rdi, %rax
    imul %r11, %rax              // rax = i*n
    lea (%rsi,%rax,8), %rcx      // rcx = &A[i*n]
    movsd (%rcx,%r10,8), %xmm2   // xmm2 = A[i*n + k]

    // sum = A[i][k] - sum_{j<k} L[i][j]*L[k][j]
    vxorpd %xmm1, %xmm1, %xmm1   // xmm1 = sum
    testl %r10d, %r10d
    jz .Linner_done_i            // if k == 0, skip inner sum

    xorl %r12d, %r12d            // j = 0
.Linner_sum_i:
    // L[i][j] at A[i*n + j], L[k][j] at A[k*n + j]
    movsd (%rcx,%r12,8), %xmm3   // xmm3 = A[i*n + j]
    // Get L[k][j] from row k: A[k*n + j]
    mov %rdi, %rax
    imul %r10, %rax              // rax = k*n
    lea (%rsi,%rax,8), %rdx      // rdx = &A[k*n]
    movsd (%rdx,%r12,8), %xmm4   // xmm4 = A[k*n + j]
    vmulsd %xmm3, %xmm4, %xmm3   // xmm3 = L[i][j]*L[k][j]
    vaddsd %xmm3, %xmm1, %xmm1   // sum += product
    inc %r12d
    cmp %r10d, %r12d
    jl .Linner_sum_i

.Linner_done_i:
    vsubsd %xmm1, %xmm2, %xmm2   // xmm2 = A[i][k] - sum
    // Divide by L[k][k]
    movsd (%rsi,%r10,8), %xmm4   // L[k][k] (careful: rsi + offset? Need address)
    // Actually get L[k][k] from correct address
    mov %rdi, %rax
    imul %r10, %rax
    lea (%rsi,%rax,8), %rdx
    movsd (%rdx,%r10,8), %xmm4
    vdivsd %xmm4, %xmm2, %xmm2   // xmm2 = result
    // Store L[i][k]
    mov %rdi, %rax
    imul %r11, %rax
    lea (%rsi,%rax,8), %rcx
    movsd %xmm2, (%rcx,%r10,8)

    inc %r11d
    cmp %rdi, %r11
    jl .Louter_i

.Lnext_k:
    inc %r10d
    cmp %rdi, %r10
    jl .Louter_loop

    // success: return 0
    xorl %eax, %eax
    ret

.Lfail:
    // find smallest k for which the top-left (k+1)x(k+1) block is not PD
    // We have that current k caused failure -> return k+1
    lea 1(%r10), %rax
    ret

.Lnot_positive_definite:
    mov $1, %rax
    ret
    .size cholesky, .-cholesky
