.section .text
.globl trmm
.type trmm, @function
trmm:
    .cfi_startproc
    # Save callee-saved registers
    pushq   %rbp
    .cfi_def_cfa_offset 16
    .cfi_offset %rbp, -16
    pushq   %rbx
    .cfi_def_cfa_offset 24
    .cfi_offset %rbx, -24
    pushq   %r12
    .cfi_def_cfa_offset 32
    .cfi_offset %r12, -32
    pushq   %r13
    .cfi_def_cfa_offset 40
    .cfi_offset %r13, -40
    pushq   %r14
    .cfi_def_cfa_offset 48
    .cfi_offset %r14, -48
    pushq   %r15
    .cfi_def_cfa_offset 56
    .cfi_offset %r15, -56

    # Arguments (System V AMD64):
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    movq    %rdi, %rbx        # m
    movq    %rsi, %r12        # n
    movq    %rdx, %r14        # A
    movq    %rcx, %r15        # B

    # Precompute strides in bytes
    movq    %rbx, %r8
    salq    $3, %r8           # r8 = m * 8
    movq    %r12, %r9
    salq    $3, %r9           # r9 = n * 8

    # Broadcast alpha to a YMM register
    vbroadcastsd %xmm0, %ymm0

    # Outer loop: i = 0 .. m-1
    xorq    %r13, %r13        # i = 0

.loop_i:
    cmpq    %rbx, %r13
    jge     .end_i

    # k_count = m - i - 1 (number of rows below i)
    movq    %rbx, %rbp
    subq    %r13, %rbp
    decq    %rbp              # rbp = k_count

    # Base pointer for row i of B: B_i = B + i * n * 8
    movq    %r13, %rax
    imulq   %r12, %rax
    salq    $3, %rax
    addq    %r15, %rax        # rax = &B[i][0]

    # Base pointer for column i of A (first used row is i+1):
    # A_col_ptr_base = A + ((i+1)*m + i) * 8
    movq    %r13, %rsi
    imulq   %rbx, %rsi
    addq    %r13, %rsi
    addq    %rbx, %rsi
    salq    $3, %rsi
    addq    %r14, %rsi        # rsi = A_col_ptr_base

    # Base pointer for row i+1 of B (first used row):
    # B_row_ptr_base = B + (i+1) * n * 8
    movq    %r13, %rdi
    incq    %rdi
    imulq   %r9, %rdi
    addq    %r15, %rdi        # rdi = B_row_ptr_base

    xorq    %r10, %r10        # j = 0

    # Vectorized loop over j (chunks of 4)
.loop_j_vec:
    leaq    4(%r10), %rcx
    cmpq    %r12, %rcx
    ja      .loop_j_scalar    # not enough elements for a full vector

    # Load B[i][j..j+3] into accumulator
    vmovupd (%rax,%r10,8), %ymm1

    # Inner loop over k = i+1 .. m-1
    testq   %rbp, %rbp
    jz      .skip_inner_vec

    movq    %rsi, %rdx                # A_ptr = A_col_ptr_base
    leaq    (%rdi,%r10,8), %rcx       # B_ptr = B_row_ptr_base + j*8
    movq    %rbp, %r11                # loop counter

.inner_loop_vec:
    vmovsd  (%rdx), %xmm2             # load A[k][i] (scalar)
    vbroadcastsd %xmm2, %ymm2         # broadcast to 4 doubles
    vmovupd (%rcx), %ymm3             # load B[k][j..j+3]
    vmulpd  %ymm3, %ymm2, %ymm3       # ymm3 = A[k][i] * B[k][j..j+3]
    vaddpd  %ymm3, %ymm1, %ymm1       # accumulate
    addq    %r8, %rdx                 # A_ptr += m*8
    addq    %r9, %rcx                 # B_ptr += n*8
    decq    %r11
    jnz     .inner_loop_vec

.skip_inner_vec:
    vmulpd  %ymm0, %ymm1, %ymm1       # multiply by alpha
    vmovupd %ymm1, (%rax,%r10,8)      # store B[i][j..j+3]
    addq    $4, %r10
    jmp     .loop_j_vec

    # Scalar loop for remaining columns (0..3 elements)
.loop_j_scalar:
    cmpq    %r12, %r10
    jge     .end_j_scalar

    vmovsd  (%rax,%r10,8), %xmm1      # load B[i][j]

    testq   %rbp, %rbp
    jz      .skip_inner_scalar

    movq    %rsi, %rdx
    leaq    (%rdi,%r10,8), %rcx
    movq    %rbp, %r11

.inner_loop_scalar:
    vmovsd  (%rdx), %xmm2             # A[k][i]
    vmovsd  (%rcx), %xmm3             # B[k][j]
    vmulsd  %xmm2, %xmm3, %xmm3       # xmm3 = A[k][i] * B[k][j]
    vaddsd  %xmm3, %xmm1, %xmm1       # accumulate
    addq    %r8, %rdx
    addq    %r9, %rcx
    decq    %r11
    jnz     .inner_loop_scalar

.skip_inner_scalar:
    vmulsd  %xmm0, %xmm1, %xmm1       # multiply by alpha
    vmovsd  %xmm1, (%rax,%r10,8)      # store B[i][j]
    incq    %r10
    jmp     .loop_j_scalar

.end_j_scalar:
    incq    %r13
    jmp     .loop_i

.end_i:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .cfi_endproc
.size trmm, .-trmm
