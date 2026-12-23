.globl trmm
.text

# void trmm(long m, long n, double alpha, const double *A, double *B)
# A is m x m unit lower triangular (only below diagonal used)
# B is m x n, overwritten by alpha * A^T * B

trmm:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # rdi = m
    # rsi = n
    # xmm0 = alpha
    # rdx = A
    # rcx = B

    # Use:
    # r8 = m, r9 = n
    # r10 = i (outer row loop)
    # r11 = j (column loop)
    # r12 = k (inner sum loop)
    # r13 = B row pointer
    # r14 = A column pointer
    # r15 = B column pointer

    movq %rdi, %r8        # r8 = m
    movq %rsi, %r9        # r9 = n

    # Broadcast alpha to ymm8
    vbroadcastsd %xmm0, %ymm8

    # Outer loop over i = 0 to m-1
    xorl %r10d, %r10d
.Loop_i:
    cmpq %r8, %r10
    jge .Done

    # For each row i, loop over columns j = 0 to n-1
    xorl %r11d, %r11d
.Loop_j:
    cmpq %r9, %r11
    jge .Next_i

    # Compute sum = alpha * sum_{k=0}^{i} A[k][i] * B[k][j]
    vxorpd %xmm9, %xmm9, %xmm9   # sum = 0

    # k loop from 0 to i
    xorl %r12d, %r12d
.Loop_k:
    cmpq %r10, %r12
    jg .Done_k

    # Load A[k][i] 
    # A[k][i] index = k*m + i
    movq %r12, %rax
    imulq %r8, %rax
    addq %r10, %rax
    leaq (%rdx,%rax,8), %r13    # address of A[k][i]

    # But if k == i, diagonal is 1 (ignore stored value)
    cmpq %r10, %r12
    je .Diag_case
    vmovsd (%r13), %xmm10
    jmp .Load_B
.Diag_case:
    movsd .Lone(%rip), %xmm10

.Load_B:
    # Load B[k][j] index = k*n + j
    movq %r12, %rax
    imulq %r9, %rax
    addq %r11, %rax
    leaq (%rcx,%rax,8), %r14    # address of B[k][j]
    vmovsd (%r14), %xmm11

    vmulsd %xmm10, %xmm11, %xmm12
    vaddsd %xmm12, %xmm9, %xmm9

    incq %r12
    jmp .Loop_k

.Done_k:
    # Multiply sum by alpha
    vmulsd %xmm8, %xmm9, %xmm9

    # Store result to B[i][j] index = i*n + j
    movq %r10, %rax
    imulq %r9, %rax
    addq %r11, %rax
    leaq (%rcx,%rax,8), %r14
    vmovsd %xmm9, (%r14)

    incq %r11
    jmp .Loop_j

.Next_i:
    incq %r10
    jmp .Loop_i

.Done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.Lone: .double 1.0
