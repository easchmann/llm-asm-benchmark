    .text
    .globl trmm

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

    # Save arguments
    movq %rdi, %r12          # m
    movq %rsi, %r13          # n
    movq %rdx, %r14          # A
    movq %rcx, %r15          # B
    vmovsd %xmm0, -8(%rbp)   # store alpha

    # Compute row-major strides
    # For B: lda = n (columns), B row stride = n*8 bytes
    # For A: lda = m, A row stride = m*8 bytes
    movq %r12, %rax
    imulq $8, %rax
    movq %rax, %r10           # A row stride in bytes
    movq %r13, %rax
    imulq $8, %rax
    movq %rax, %r11           # B row stride in bytes

    # Main loop over rows i from m-1 down to 0 (to allow in-place updates)
    movq %r12, %rcx
    decq %rcx                 # i = m-1
.Lrow_loop:
    cmp $0, %rcx
    jl .Ldone

    # Load B[i][0..n-1] into vector registers? 
    # For each i, we update B[i][j] = alpha*(B[i][j] + sum_{k>i} A[k][i]*B[k][j])
    # We'll do it by first computing the update for each j, vectorized over n if possible.
    # Since n can be arbitrary, we'll loop over j.
    xorq %r8, %r8             # j = 0
.Lcol_loop:
    cmpq %r13, %r8
    jge .Lnext_row

    # Compute address of B[i][j] = B + i*n + j
    movq %r11, %rbx
    imulq %rcx, %rbx          # i * B_row_stride
    addq %r8, %rbx
    shlq $3, %rbx             # byte offset
    leaq (%r15,%rbx), %r10    # ptr to B[i][j]

    # Initialize sum = B[i][j]
    vmovsd (%r10), %xmm1      # sum = B[i][j]

    # sum over k from i+1 to m-1: A[k][i]*B[k][j]
    movq %rcx, %rax
    incq %rax                 # k = i+1
    cmpq %r12, %rax
    jge .Lno_sum

.Lsum_loop:
    # A[k][i] address: A + k*m + i
    movq %r10, %rbx           # reuse r10? careful — r10 is needed later
    movq %r14, %rdx
    movq %r12, %rdi
    imulq %rax, %rdi          # k*m
    addq %rdi, %rdx
    addq %rcx, %rdx           # + i
    shlq $3, %rdx
    vmovsd (%r14,%rdx), %xmm2 # A[k][i]

    # B[k][j] address: B + k*n + j
    movq %r11, %rbx
    imulq %rax, %rbx          # k * B_row_stride
    addq %r8, %rbx
    shlq $3, %rbx
    vmovsd (%r15,%rbx), %xmm3

    # sum += A[k][i] * B[k][j]
    vmulsd %xmm3, %xmm2, %xmm4
    vaddsd %xmm4, %xmm1, %xmm1

    incq %rax
    cmpq %r12, %rax
    jl .Lsum_loop

.Lno_sum:
    # result = alpha * (B[i][j] + sum)
    vmovsd -8(%rbp), %xmm0
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r10)      # store back to B[i][j]

    incq %r8
    jmp .Lcol_loop

.Lnext_row:
    decq %rcx
    jmp .Lrow_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
