.text
.globl trmm
.type trmm, @function

trmm:
    # void trmm(long m, long n, double alpha, const double *A, double *B)
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    # B = alpha * A^T * B
    # A is m x m unit lower triangular (row-major): A[k][i] valid for k >= i, A[i][i] = 1
    # B is m x n (row-major), overwritten in place
    #
    # (A^T B)[i][j] = sum_{k=0}^{m-1} A^T[i][k] * B[k][j]
    #               = sum_{k=0}^{m-1} A[k][i] * B[k][j]
    # A[k][i] is 0 for k < i, A[i][i] = 1, and stored value for k > i.
    # So: (A^T B)[i][j] = B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
    #
    # We process i from 0 to m-1 (top to bottom). When computing row i,
    # rows 0..i-1 of B have already been overwritten, but rows i..m-1 are
    # still original since we haven't touched them yet.
    
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    
    movq    %rdi, %r8       # r8 = m
    movq    %rsi, %r9       # r9 = n  
    movq    %rdx, %r10      # r10 = A
    movq    %rcx, %r11      # r11 = B
    # alpha in xmm0
    
    testq   %r8, %r8
    jle     .Lret
    testq   %r9, %r9
    jle     .Lret
    
    # i = 0
    xorl    %r12d, %r12d    # r12 = i = 0
    
.Louter:
    # j = 0
    xorl    %r13d, %r13d    # r13 = j = 0
    
    # Compute base of row i in B: B + i * n
    movq    %r12, %rax
    imulq   %r9, %rax       # rax = i * n
    leaq    (%r11, %rax), %rax   # rax = &B[i][0]
    
.Lmiddle:
    # sum = B[i][j] (still original)
    movsd   (%rax, %r13, 8), %xmm1
    
    # k = i + 1
    movq    %r12, %r14
    incq    %r14            # r14 = k = i + 1
    
    # If k >= m, no inner loop
    cmpq    %r8, %r14
    jge     .Lskip_k
    
.Lk_loop:
    # term = A[k][i] * B[k][j]
    # A[k][i]: A + k*m + i
    movq    %r14, %rbx
    imulq   %r8, %rbx       # rbx = k * m
    addq    %r12, %rbx      # rbx = k * m + i
    movsd   (%r10, %rbx, 8), %xmm2   # xmm2 = A[k][i]
    
    # B[k][j]: B + k*n + j
    movq    %r14, %rbx
    imulq   %r9, %rbx       # rbx = k * n
    addq    %r13, %rbx      # rbx = k * n + j
    movsd   (%r11, %rbx, 8), %xmm3   # xmm3 = B[k][j]
    
    mulsd   %xmm3, %xmm2    # xmm2 = A[k][i] * B[k][j]
    addsd   %xmm2, %xmm1    # xmm1 += term
    
    incq    %r14            # k++
    cmpq    %r8, %r14
    jl      .Lk_loop
    
.Lskip_k:
    # B[i][j] = alpha * sum
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rax, %r13, 8)
    
    # j++
    incq    %r13
    cmpq    %r9, %r13
    jl      .Lmiddle
    
    # i++
    incq    %r12
    cmpq    %r8, %r12
    jl      .Louter
    
.Lret:
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size trmm, .-trmm
