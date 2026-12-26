    .text
    .globl syrk
    .type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# System V ABI:
#   %rdi = n
#   %rsi = m
#   %xmm0 = alpha
#   %xmm1 = beta
#   %r8 = C
#   %r9 = A

syrk:
    pushq %rbp
    pushq %r15
    pushq %r14
    pushq %r13
    pushq %r12
    pushq %rbx
    pushq %r11
    pushq %r10
    pushq %rcx
    pushq %rdx

    # Save arguments
    movq %rdi, %r12   # n
    movq %rsi, %r13   # m
    movq %r8, %r14    # C
    movq %r9, %r15    # A
    
    # Save alpha and beta in xmm registers
    movsd %xmm0, %xmm6   # alpha
    movsd %xmm1, %xmm7   # beta
    
    # Loop over i from 0 to n-1
    xorl %r10d, %r10d    # i = 0
    
.Lloop_i:
    cmpq %r10, %r12
    jge .Ldone
    
    # i is in %r10
    # A[i] starts at A + i*m*8
    # C[i] starts at C + i*n*8
    
    movq %r10, %r11
    imulq %r13, %r11   # r11 = i * m
    shlq $3, %r11      # r11 = i * m * 8 = byte offset for A[i]
    leaq (%r15,%r11), %rbx   # rbx = &A[i][0]
    
    movq %r10, %r11
    imulq %r12, %r11   # r11 = i * n
    shlq $3, %r11      # r11 = i * n * 8
    leaq (%r14,%r11), %rax  # rax = &C[i][0]
    
    # Now loop j from 0 to i
    xorl %ecx, %ecx    # j = 0
    
.Lloop_j:
    cmpq %rcx, %r10
    jg .Lend_j         # if j > i, end
    
    # A[j] is at A + j*m*8
    movq %rcx, %r11
    imulq %r13, %r11   # r11 = j * m
    shlq $3, %r11
    leaq (%r15,%r11), %r8    # r8 = &A[j][0]
    
    # Compute dot product of A[i] (at %rbx) and A[j] (at %r8)
    # Sum over k=0 to m-1
    pxor %xmm2, %xmm2    # dot = 0
    xorl %edx, %edx      # k = 0
    
.Linner_k:
    cmpq %rdx, %r13
    jge .Lend_k          # if k >= m, break
    
    # Load A[i][k] and A[j][k]
    # A[i][k] is at rbx + k*8
    # A[j][k] is at r8 + k*8
    
    movq %rdx, %r11
    shlq $3, %r11         # r11 = k*8
    
    movsd (%rbx,%r11), %xmm3   # A[i][k]
    movsd (%r8,%r11), %xmm4    # A[j][k]
    mulsd %xmm4, %xmm3         # xmm3 = A[i][k]*A[j][k]
    addsd %xmm3, %xmm2         # dot += product
    
    incq %rdx
    jmp .Linner_k
    
.Lend_k:
    # Now xmm2 = dot product
    # C[i][j] is at C + i*n + j = rax + j*8
    # rax = &C[i][0], so C[i][j] is at rax + j*8
    movq %rcx, %r11
    shlq $3, %r11         # r11 = j*8
    
    # Load C[i][j]
    movsd (%rax,%r11), %xmm3   # C[i][j]
    mulsd %xmm7, %xmm3         # beta * C[i][j]
    mulsd %xmm6, %xmm2         # alpha * dot
    addsd %xmm2, %xmm3         # beta*C[i][j] + alpha*dot
    
    # Store back
    movsd %xmm3, (%rax,%r11)
    
    incq %rcx
    jmp .Lloop_j
    
.Lend_j:
    incq %r10
    jmp .Lloop_i
    
.Ldone:
    popq %rdx
    popq %rcx
    popq %r10
    popq %r11
    popq %rbx
    popq %r12
    popq %r13
    popq %r14
    popq %r15
    popq %rbp
    ret

    .size syrk, .-syrk
