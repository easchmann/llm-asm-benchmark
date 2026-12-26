    .text
    .globl cholesky
    .type cholesky, @function

// long cholesky(long n, double *A)
// rdi = n
// rsi = A

cholesky:
    // n >= 1 by contract, but if n <= 0 return 1 (should not happen)
    test %rdi, %rdi
    jle .Lnot_positive_definite

    xorl %r10d, %r10d             // r10d = k (loop counter)
    vxorpd %ymm15, %ymm15, %ymm15 // zero vector (used for comparisons)

.Louter_loop:
    // Compute address of row k: A + k*n*8
    mov %rdi, %rax                // rax = n
    imul %r10, %rax               // rax = k*n
    lea (%rsi,%rax,8), %rcx       // rcx = &A[k*n]

    // Load A[k][k]
    movsd (%rcx,%r10,8), %xmm0    // xmm0 = A[k*n + k]

    // Compute sum = A[k][k] - sum_{j<k} L[k][j]^2
    vxorpd %xmm1, %xmm1, %xmm1
    testl %r10d, %r10d
    jz .Ldiag_done                // if k == 0, skip inner sum

    xorl %r11d, %r11d             // j = 0
.Ldiag_sum:
    movsd (%rcx,%r11,8), %xmm2    // xmm2 = A[k*n + j] = L[k][j] (already overwritten for j<k)
    vmulsd %xmm2, %xmm2, %xmm2    // xmm2 = L[k][j]^2
    vaddsd %xmm2, %xmm1, %xmm1    // sum += L[k][j]^2
    inc %r11d
    cmp %r10d, %r11d
    jl .Ldiag_sum

.Ldiag_done:
    vsubsd %xmm1, %xmm0, %xmm0    // xmm0 = A[k][k] - sum
    // Check if positive (dt > 0), and not NaN
    vucomisd %xmm0, %xmm0
    jp .Lfail                     // NaN -> fail
    vxorpd %xmm7, %xmm7, %xmm7
    vucomisd %xmm7, %xmm0
    jbe .Lfail                    // not > 0 -> fail

    // Compute and store L[k][k] = sqrt(diag)
    vsqrtsd %xmm0, %xmm0, %xmm0
    movsd %xmm0, (%rcx,%r10,8)

    // Now compute L[i][k] for i = k+1 .. n-1
    lea 1(%r10), %r11d            // i = k+1
    cmp %rdi, %r11
    jge .Lnext_k                  // if i >= n, done with column

.Louter_i:
    // Compute address of row i: A + i*n*8
    mov %rdi, %rax
    imul %r11, %rax               // rax = i*n
    lea (%rsi,%rax,8), %rcx       // rcx = &A[i*n]

    // Load A[i][k] (original value, before overwriting)
    movsd (%rcx,%r10,8), %xmm2    // xmm2 = A[i*n + k]

    // sum = 0
    vxorpd %xmm1, %xmm1, %xmm1
    testl %r10d, %r10d
    jz .Linner_done_i             // if k == 0, skip inner sum

    xorl %r8d, %r8d               // j = 0 (use r8, caller-saved)
.Linner_sum_i:
    // L[i][j] at A[i*n + j] (already overwritten for j<k)
    movsd (%rcx,%r8,8), %xmm3     // xmm3 = L[i][j]
    // L[k][j] at A[k*n + j]
    mov %rdi, %rax
    imul %r10, %rax               // rax = k*n
    lea (%rsi,%rax,8), %rdx       // rdx = &A[k*n]
    movsd (%rdx,%r8,8), %xmm4     // xmm4 = L[k][j]
    vmulsd %xmm3, %xmm4, %xmm3    // xmm3 = L[i][j]*L[k][j]
    vaddsd %xmm3, %xmm1, %xmm1    // sum += product
    inc %r8d
    cmp %r10d, %r8d
    jl .Linner_sum_i

.Linner_done_i:
    // xmm2 = A[i][k] - sum
    vsubsd %xmm1, %xmm2, %xmm2
    // Divide by L[k][k]
    mov %rdi, %rax
    imul %r10, %rax
    lea (%rsi,%rax,8), %rdx
    movsd (%rdx,%r10,8), %xmm4    // L[k][k]
    vdivsd %xmm4, %xmm2, %xmm2    // xmm2 = result
    // Store L[i][k] at A[i*n + k]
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
    // current k caused failure -> return k+1
    lea 1(%r10), %rax
    ret

.Lnot_positive_definite:
    mov $1, %rax
    ret
    .size cholesky, .-cholesky
