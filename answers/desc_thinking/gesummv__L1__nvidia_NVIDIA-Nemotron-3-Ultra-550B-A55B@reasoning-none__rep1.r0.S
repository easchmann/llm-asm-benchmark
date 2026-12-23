.text
.global gesummv
.type gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B, double *tmp,
#              const double *x, double *y)
#
# System V AMD64 ABI:
# rdi = n (long)
# xmm0 = alpha (double)
# xmm1 = beta  (double)
# rsi = A
# rdx = B
# rcx = tmp
# r8  = x
# r9  = y

gesummv:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Assign arguments to callee-saved registers for convenience
    movq    %rdi, %r15        # r15 = n
    movq    %rsi, %r14        # r14 = A
    movq    %rdx, %r13        # r13 = B
    movq    %rcx, %r12        # r12 = tmp
    movq    %r8,  %rbp        # rbp = x
    movq    %r9,  %rbx        # rbx = y

    # Broadcast alpha and beta to full YMM registers (4 doubles each)
    vbroadcastsd %xmm0, %ymm0     # ymm0 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm1, %ymm1     # ymm1 = [beta,  beta,  beta,  beta]

    # Row loop: for each i in 0..n-1
    xorq    %rax, %rax            # rax = i (row index)
.L_row_loop:
    cmpq    %r15, %rax
    jge     .L_done               # if i >= n, exit

    # Compute base pointers for row i of A and B
    # row_offset = i * n * 8
    movq    %rax, %r8
    imulq   %r15, %r8             # r8 = i * n
    leaq    (%r14,%r8,8), %rsi    # rsi = A + i*n*8 (row i of A)
    leaq    (%r13,%r8,8), %rdi    # rdi = B + i*n*8 (row i of B)

    # Pointers for tmp[i] and y[i]
    leaq    (%r12,%rax,8), %r10   # r10 = &tmp[i]
    leaq    (%rbx,%rax,8), %r11   # r11 = &y[i]

    # Vector accumulators for sumA and sumB (4-way)
    vxorpd  %ymm2, %ymm2, %ymm2   # ymm2 = sumA_vec = 0
    vxorpd  %ymm3, %ymm3, %ymm3   # ymm3 = sumB_vec = 0

    # Vectorized column loop: process 4 columns per iteration
    xorq    %r8, %r8              # r8 = j (column index)
.L_col_vec_loop:
    leaq    4(%r8), %r9           # r9 = j+4
    cmpq    %r15, %r9
    jg      .L_col_vec_done       # if j+4 > n, break (remainder handled later)

    # Load 4 elements of x[j..j+3]
    vmovupd (%rbp,%r8,8), %ymm4   # ymm4 = x[j..j+3]
    # Load 4 elements of A[i][j..j+3]
    vmovupd (%rsi,%r8,8), %ymm5   # ymm5 = A[i][j..j+3]
    # Load 4 elements of B[i][j..j+3]
    vmovupd (%rdi,%r8,8), %ymm6   # ymm6 = B[i][j..j+3]

    # FMA: sumA += A * x; sumB += B * x
    vfmadd231pd %ymm4, %ymm5, %ymm2
    vfmadd231pd %ymm4, %ymm6, %ymm3

    movq    %r9, %r8              # j += 4
    jmp     .L_col_vec_loop
.L_col_vec_done:

    # Horizontal reduction of vector accumulators to scalar (xmm2 = sumA, xmm3 = sumB)
    # sumA
    vextractf128 $1, %ymm2, %xmm4     # high 128 bits
    vaddpd       %xmm4, %xmm2, %xmm2  # add high to low
    vhaddpd      %xmm2, %xmm2, %xmm2  # horizontal add (low 64 bits = sum)
    # sumB
    vextractf128 $1, %ymm3, %xmm5
    vaddpd       %xmm5, %xmm3, %xmm3
    vhaddpd      %xmm3, %xmm3, %xmm3

    # Scalar remainder loop for columns (j from current r8 to n-1)
.L_col_scalar_loop:
    cmpq    %r15, %r8
    jge     .L_col_scalar_done

    # Load x[j], A[i][j], B[i][j]
    vmovsd  (%rbp,%r8,8), %xmm4
    vmovsd  (%rsi,%r8,8), %xmm5
    vmovsd  (%rdi,%r8,8), %xmm6

    # sumA += A[i][j] * x[j]
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    # sumB += B[i][j] * x[j]
    vmulsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3

    incq    %r8
    jmp     .L_col_scalar_loop
.L_col_scalar_done:

    # Store tmp[i] = sumA
    vmovsd  %xmm2, (%r10)

    # Compute y[i] = alpha * sumA + beta * sumB
    vmulsd  %xmm0, %xmm2, %xmm2     # xmm2 = alpha * sumA
    vmulsd  %xmm1, %xmm3, %xmm3     # xmm3 = beta  * sumB
    vaddsd  %xmm3, %xmm2, %xmm2     # xmm2 = alpha*sumA + beta*sumB
    vmovsd  %xmm2, (%r11)           # y[i] = result

    # Next row
    incq    %rax
    jmp     .L_row_loop

.L_done:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gesummv, .-gesummv
