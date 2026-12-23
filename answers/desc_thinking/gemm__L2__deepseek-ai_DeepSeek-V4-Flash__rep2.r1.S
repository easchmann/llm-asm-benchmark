.globl gemm
.text

# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
# rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta, rcx = C, r8 = A, r9 = B

gemm:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                 # alignment

    # Move parameters to callee-saved registers
    movq    %rdi, %r12               # ni
    movq    %rsi, %r13               # nj
    movq    %rdx, %r14               # nk
    movsd   %xmm0, %xmm4             # alpha
    movsd   %xmm1, %xmm5             # beta
    movq    %rcx, %r15               # C
    movq    %r8, %rbx                # A
    movq    %r9, %r11                # B

    # Broadcast alpha and beta to ymm for vector usage (for later, but we can just use scalar)
    # We'll keep alpha and beta in xmm4, xmm5

    # Loop over rows i
    xorq    %r10, %r10               # i = 0
.Li_loop:
    cmpq    %r12, %r10
    jge     .Ldone

    # Loop over columns j
    xorq    %r9, %r9                 # j = 0
.Lj_loop:
    cmpq    %r13, %r9
    jge     .Lnext_i

    # Compute dot product for C[i][j] = sum_k A[i][k] * B[k][j]
    # Use scalar double accumulation to avoid vector reduction complexity
    vxorpd  %xmm0, %xmm0, %xmm0     # acc = 0.0

    # Compute pointers:
    # A_row = A + i*nk
    movq    %rbx, %rax
    imulq   %r14, %r10, %rdx         # i*nk
    addq    %rdx, %rax               # rax = A + i*nk

    # B_col = B + j (column offset), we will step by nj
    movq    %r11, %rcx
    addq    %r9, %rcx                # rcx = B + j

    # Loop over k
    xorq    %r8, %r8                 # k = 0
.Lk_loop:
    cmpq    %r14, %r8
    jge     .Lafter_k

    # Load A[i][k] and B[k][j]
    movsd   (%rax), %xmm1            # A[i][k]
    movsd   (%rcx), %xmm2            # B[k][j]

    # acc += A*B
    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    # Advance pointers: A next element (k+1) is +8 bytes; B next row is +nj*8
    addq    $8, %rax
    movq    %r13, %rdi
    shlq    $3, %rdi                 # nj*8
    addq    %rdi, %rcx

    incq    %r8
    jmp     .Lk_loop

.Lafter_k:
    # Compute result = alpha*dot + beta*C[i][j]
    # Load C[i][j]
    movq    %r15, %rdi
    imulq   %r13, %r10, %rsi         # i*nj
    addq    %rsi, %rdi
    addq    %r9, %rdi                # C + i*nj + j
    movsd   (%rdi), %xmm1            # C_ij

    # alpha * dot
    vmulsd  %xmm0, %xmm4, %xmm0
    # beta * C_ij
    vmulsd  %xmm1, %xmm5, %xmm1
    # sum
    vaddsd  %xmm1, %xmm0, %xmm0

    # Store result
    movsd   %xmm0, (%rdi)

    incq    %r9
    jmp     .Lj_loop

.Lnext_i:
    incq    %r10
    jmp     .Li_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
