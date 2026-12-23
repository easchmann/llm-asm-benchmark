# x86-64 assembly implementation of GEMM
# C = alpha * A * B + beta * C
# A is ni x nk, B is nk x nj, C is ni x nj, all row-major
# System V calling convention:
#   %rdi = ni
#   %rsi = nj
#   %rdx = nk
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rcx = C
#   %r8 = A
#   %r9 = B

    .globl gemm
    .type gemm, @function

gemm:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    pushq   %r11
    pushq   %r10

    # Arguments:
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rcx = C
    # %r8 = A
    # %r9 = B

    # Move to callee-saved registers
    movq    %rdi, %r12    # ni
    movq    %rsi, %r13    # nj
    movq    %rdx, %r14    # nk
    movq    %rcx, %r15    # C
    movq    %r8, %rbx     # A
    movq    %r9, %r11     # B

    # Check if any dimension is zero (though problem says at least 1)
    cmpq    $0, %r12
    jle     .Lend
    cmpq    $0, %r13
    jle     .Lend
    cmpq    $0, %r14
    jle     .Lend

    # Triple loop implementation
    # for i = 0 to ni-1
    #   for j = 0 to nj-1
    #     sum = 0.0
    #     for k = 0 to nk-1
    #       sum += A[i*nk+k] * B[k*nj+j]
    #     C[i*nj+j] = alpha * sum + beta * C[i*nj+j]

    # Outer loop: i
    xorq    %r10, %r10   # i = 0
    .Louter_loop:
    cmpq    %r12, %r10
    jge     .Lend

    # Row pointer for A: A + i * nk * 8
    movq    %r10, %rax
    imulq   %r14, %rax    # rax = i * nk
    shlq    $3, %rax       # rax = i * nk * 8
    addq    %rbx, %rax    # rax = &A[i*nk]
    movq    %rax, %r8     # save A row pointer in r8

    # Row pointer for C: C + i * nj * 8
    movq    %r10, %rax
    imulq   %r13, %rax    # rax = i * nj
    shlq    $3, %rax       # rax = i * nj * 8
    addq    %r15, %rax    # rax = &C[i*nj]
    movq    %rax, %rcx    # save C row pointer in rcx

    # Inner loop: j
    xorq    %rsi, %rsi     # j = 0
    .Lmid_loop:
    cmpq    %r13, %rsi
    jge     .Lnext_i

    # B_col = B + j * 8
    movq    %rsi, %rax
    shlq    $3, %rax       # rax = j * 8
    addq    %r11, %rax    # rax = &B[j] (column j of B)
    movq    %rax, %rdx     # save B_col in rdx

    # Compute dot product: sum = 0; for k=0..nk-1: sum += A_row[k] * B_col[k]
    # A_row[k] = r8 + k*8 (contiguous)
    # B_col[k] = rdx + k*nj*8

    # sum = 0.0
    xorps   %xmm2, %xmm2   # sum = 0.0

    xorq    %rdi, %rdi     # k = 0
    .Linner_loop:
    cmpq    %r14, %rdi
    jge     .Lapply_c

    # Load A_row[k]
    movq    %rdi, %rax
    shlq    $3, %rax       # rax = k * 8
    addq    %r8, %rax      # rax = &A_row[k]
    movsd   (%rax), %xmm3  # xmm3 = A[i,k]

    # Load B_col[k] = B + (k*nj + j)*8
    movq    %rdi, %rax
    imulq   %r13, %rax     # rax = k * nj
    addq    %rsi, %rax     # rax = k * nj + j
    shlq    $3, %rax       # rax = (k*nj + j) * 8
    addq    %r11, %rax    # rax = &B[k*nj + j]
    movsd   (%rax), %xmm4  # xmm4 = B[k,j]

    # Multiply and add
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2   # sum += A[i,k] * B[k,j]

    incq    %rdi
    jmp     .Linner_loop

    .Lapply_c:
    # C[i,j] = alpha * sum + beta * C[i,j]
    # C[i,j] is at rcx + j*8
    movq    %rsi, %rax
    shlq    $3, %rax       # rax = j * 8
    addq    %rcx, %rax     # rax = &C[i,j]
    movsd   (%rax), %xmm3  # xmm3 = C[i,j]
    mulsd   %xmm1, %xmm3   # xmm3 = beta * C[i,j]

    mulsd   %xmm0, %xmm2   # xmm2 = alpha * sum
    addsd   %xmm3, %xmm2   # xmm2 = alpha * sum + beta * C[i,j]

    movsd   %xmm2, (%rax)  # C[i,j] = xmm2

    incq    %rsi
    jmp     .Lmid_loop

    .Lnext_i:
    incq    %r10
    jmp     .Louter_loop

    .Lend:
    popq    %r10
    popq    %r11
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size gemm, .-gemm
