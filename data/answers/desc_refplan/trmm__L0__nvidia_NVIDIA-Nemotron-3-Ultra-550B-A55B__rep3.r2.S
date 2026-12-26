.text
.globl trmm
.type trmm, @function
trmm:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Arguments:
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

    # Broadcast alpha to ymm0
    vbroadcastsd    %xmm0, %ymm0

    # Compute row_stride = 8 * n  (bytes per row of B)
    movq    %rsi, %r13
    shlq    $3, %r13            # r13 = 8*n

    # Compute n_vec = n & -4 (multiple of 4 elements)
    movq    %rsi, %r12
    andq    $-4, %r12           # r12 = n_vec

    # Compute vec_limit_bytes = n_vec * 8
    leaq    (,%r12,8), %r14     # r14 = 8 * n_vec

    # Initialize i = 0
    xorq    %r9, %r9            # r9 = i

    # Initialize pointer to row i of B
    movq    %rcx, %r8           # r8 = B + i * row_stride (i=0)

.loop_i:
    cmpq    %rdi, %r9           # compare i with m
    jge     .end_i

    # Compute initial A pointer for k = i+1: A + 8*((i+1)*m + i)
    # rax = i*m + m + i = i*(m+1) + m
    movq    %r9, %rax
    imulq   %rdi, %rax          # rax = i*m
    addq    %rdi, %rax          # rax = i*m + m
    addq    %r9, %rax           # rax = i*m + m + i
    shlq    $3, %rax            # rax = 8*(i*m + m + i)
    addq    %rdx, %rax          # rax = A + 8*((i+1)*m + i)

    # k = i+1
    movq    %r9, %r11
    incq    %r11                # r11 = k

.loop_k:
    cmpq    %rdi, %r11          # compare k with m
    jge     .end_k

    # Broadcast A[k][i] to ymm2
    vbroadcastsd    (%rax), %ymm2

    # Compute pointer to row k of B: B + k * row_stride
    movq    %r11, %r10
    imulq   %r13, %r10          # r10 = k * row_stride
    addq    %rcx, %r10          # r10 = B + k * row_stride

    # Vector loop over columns (4 doubles per iteration)
    xorq    %rbx, %rbx          # byte offset
    cmpq    %r14, %rbx
    jge     .end_j_vec
.loop_j_vec:
    vmovupd (%r8,%rbx), %ymm3       # load B[i][j]
    vmovupd (%r10,%rbx), %ymm4      # load B[k][j]
    vmulpd  %ymm2, %ymm4, %ymm4     # multiply by A[k][i]
    vaddpd  %ymm4, %ymm3, %ymm3     # accumulate
    vmovupd %ymm3, (%r8,%rbx)       # store back
    addq    $32, %rbx               # advance by 4*8 bytes
    cmpq    %r14, %rbx
    jl      .loop_j_vec
.end_j_vec:

    # Scalar tail loop (remaining columns)
    movq    %r12, %rbx          # element index = n_vec
.loop_j_scalar:
    cmpq    %rsi, %rbx
    jge     .end_j_scalar
    vmovsd  (%r8,%rbx,8), %xmm3
    vmovsd  (%r10,%rbx,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)
    incq    %rbx
    jmp     .loop_j_scalar
.end_j_scalar:

    # Advance A pointer to next k: add 8*m
    leaq    (%rax,%rdi,8), %rax
    incq    %r11
    jmp     .loop_k

.end_k:
    # Scale row i by alpha (vector part)
    xorq    %rbx, %rbx
    cmpq    %r14, %rbx
    jge     .end_j_scale_vec
.loop_j_scale_vec:
    vmovupd (%r8,%rbx), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx)
    addq    $32, %rbx
    cmpq    %r14, %rbx
    jl      .loop_j_scale_vec
.end_j_scale_vec:

    # Scale row i by alpha (scalar tail)
    movq    %r12, %rbx
.loop_j_scale_scalar:
    cmpq    %rsi, %rbx
    jge     .end_j_scale_scalar
    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)
    incq    %rbx
    jmp     .loop_j_scale_scalar
.end_j_scale_scalar:

    # Advance to next row i
    addq    %r13, %r8           # r8 += row_stride
    incq    %r9
    jmp     .loop_i

.end_i:
    # Restore callee-saved registers
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

.size trmm, .-trmm
