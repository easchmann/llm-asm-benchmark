.globl trmm
.text

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

trmm:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r8          # r8 = m
    movq %rsi, %r9          # r9 = n
    movsd %xmm0, %xmm7      # save alpha in xmm7
    
    # Loop over i from 0 to m-1
    xorq %r10, %r10         # i = 0
.Li_loop:
    cmpq %r8, %r10
    jge .Ldone
    
    # Loop over j from 0 to n-1
    xorq %r11, %r11         # j = 0
.Lj_loop:
    cmpq %r9, %r11
    jge .Lnext_i
    
    # Compute address of B[i][j] = B + (i*n + j)*8
    movq %r10, %rax         # rax = i
    imulq %r9, %rax         # rax = i*n
    addq %r11, %rax         # rax = i*n + j
    leaq (%rcx,%rax,8), %r12 # r12 = &B[i][j]
    
    # Load current B[i][j] into xmm0
    movsd (%r12), %xmm0
    
    # Loop over k from i+1 to m-1
    leaq 1(%r10), %r13      # k = i+1
.Lk_loop:
    cmpq %r8, %r13
    jge .Lapply_alpha
    
    # Compute address of A[k][i] = A + (k*m + i)*8
    movq %r13, %rax         # rax = k
    imulq %r8, %rax         # rax = k*m
    addq %r10, %rax         # rax = k*m + i
    leaq (%rdx,%rax,8), %r14 # r14 = &A[k][i]
    
    # Compute address of B[k][j] = B + (k*n + j)*8
    movq %r13, %rax         # rax = k
    imulq %r9, %rax         # rax = k*n
    addq %r11, %rax         # rax = k*n + j
    leaq (%rcx,%rax,8), %r15 # r15 = &B[k][j]
    
    # Load A[k][i] and B[k][j], compute A[k][i] * B[k][j], add to sum
    movsd (%r14), %xmm1     # xmm1 = A[k][i]
    movsd (%r15), %xmm2     # xmm2 = B[k][j]
    mulsd %xmm1, %xmm2      # xmm2 = A[k][i] * B[k][j]
    addsd %xmm2, %xmm0      # xmm0 += A[k][i] * B[k][j]
    
    incq %r13
    jmp .Lk_loop
    
.Lapply_alpha:
    mulsd %xmm7, %xmm0      # xmm0 *= alpha
    movsd %xmm0, (%r12)     # store result back to B[i][j]
    
    incq %r11
    jmp .Lj_loop
    
.Lnext_i:
    incq %r10
    jmp .Li_loop
    
.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
