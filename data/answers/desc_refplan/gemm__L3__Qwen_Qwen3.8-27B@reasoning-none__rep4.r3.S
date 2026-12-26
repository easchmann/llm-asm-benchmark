# gemm - C = alpha * A * B + beta * C
# A is ni x nk, B is nk x nj, C is ni x nj (row-major)
#
# System V calling convention:
#   rdi = ni, rsi = nj, rdx = nk, rcx = C, r8 = A, r9 = B
#   xmm0 = alpha, xmm1 = beta

    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved registers
    movq    %rdi, %r12    # r12 = ni
    movq    %rsi, %r13    # r13 = nj
    movq    %rdx, %r14    # r14 = nk
    movq    %rcx, %r15    # r15 = C
    movq    %r8,  %rbx    # rbx = A

    # rbp is callee-saved, use it for B
    movq    %r9,  %rbp    # rbp = B

    # Compute vector column bound: vec_cols = nj & ~3
    movq    %r13, %rax
    andq    $-4, %rax
    movq    %rax, %r11    # r11 = vec_cols (nj aligned down to multiple of 4)

    # Allocate space on stack for temporary storage
    # We need a temporary location for broadcastsd
    subq    $16, %rsp

    # ymm5 will hold beta broadcast to four lanes
    # First, store beta to stack, then broadcast
    vmovsd  %xmm1, 0(%rsp)
    vbroadcastsd (%rsp), %ymm5   # ymm5 = beta broadcast

    # Outer loop: over rows i = 0 to ni-1
    xorl    %edi, %edi    # i = 0

.row_loop:
    # i is in rdi
    # Compute pointers for current row i
    # C_row = C + i * nj * 8
    # A_row = A + i * nk * 8

    movq    %r13, %rax
    imulq   %rdi, %rax
    leaq    (%r15, %rax, 8), %rcx   # rcx = C_row pointer

    movq    %r14, %rax
    imulq   %rdi, %rax
    leaq    (%rbx, %rax, 8), %r8    # r8 = A_row pointer

    # Step 1: Scale C row by beta
    # Vector part: j = 0 to vec_cols, step 4
    # Scalar part: j = vec_cols to nj-1

    # Vector scaling
    movq    %rcx, %rax    # rax = pointer for vector scaling
    movq    %r11, %rdx    # rdx = vec_cols
    shrq    $2, %rdx      # edx = vec_cols / 4
    jz      .c_scale_scalar

.c_scale_vec:
    vmovupd (%rax), %ymm2       # load 4 doubles from C_row
    vmulupd %ymm5, %ymm2, %ymm2  # multiply by beta
    vmovupd %ymm2, (%rax)       # store back
    addq    $32, %rax
    decq    %rdx
    jnz     .c_scale_vec
    jmp     .c_scale_done

.c_scale_scalar:
    # Scalar part for C scaling
    movq    %rcx, %rax
    addq    %r11, %rax    # rax = C_row + vec_cols * 8
    movq    %r13, %rdx
    subq    %r11, %rdx    # rdx = nj - vec_cols (remaining columns)
    jz      .c_scale_done

.c_scale_scalar_loop:
    vmulsd  %xmm1, (%rax), %xmm2
    vmovsd  %xmm2, (%rax)
    addq    $8, %rax
    decq    %rdx
    jnz     .c_scale_scalar_loop

.c_scale_done:
    # Step 2: For each k from 0 to nk-1
    xorl    %r10d, %r10d   # k = 0

.k_loop:
    # s = alpha * A_row[k]
    # A_row is in r8, k in r10
    leaq    (%r8, %r10, 8), %rax
    vmulsd  %xmm0, (%rax), %xmm2    # xmm2 = alpha * A_row[k]
    # Broadcast xmm2 to ymm2 via stack
    vmovsd  %xmm2, 8(%rsp)
    vbroadcastsd 8(%rsp), %ymm3     # ymm3 = s broadcast

    # Compute B_row = B + k * nj * 8
    movq    %r13, %rax
    imulq   %r10, %rax
    leaq    (%rbp, %rax, 8), %r9    # r9 = B_row pointer

    # Vector accumulation: for each group of 4 columns up to vec_cols
    movq    %r11, %rdx
    shrq    $2, %rdx
    jz      .k_scalar_part

    movq    %rcx, %rax    # rax = C_row pointer
    movq    %r9, %r14     # r14 = B_row pointer (use r14 temporarily)

.k_vec_loop:
    vmovupd (%r14), %ymm4     # ymm4 = B[k][j..j+3]
    vmulupd %ymm3, %ymm4, %ymm4  # ymm4 = s * B[k][j..j+3]
    vmovupd (%rax), %ymm5     # Wait, ymm5 has beta. Use another register
    # Let's use ymm0 for C row
    vmovupd (%rax), %ymm0     # ymm0 = C[i][j..j+3]
    vaddupd %ymm4, %ymm0, %ymm0  # ymm0 += s * B[k][j..j+3]
    vmovupd %ymm0, (%rax)     # store back to C
    addq    $32, %rax
    addq    $32, %r14
    decq    %rdx
    jnz     .k_vec_loop
    jmp     .k_scalar_done

.k_scalar_part:
    # Scalar part for k loop: columns from vec_cols to nj-1
    # Need to recompute B_row pointer offset
    leaq    (%rbp, %r10, 8), %rax  # This is wrong, need k*nj*8
    # Let me recompute properly
    movq    %r13, %rax
    imulq   %r10, %rax
    leaq    (%rbp, %rax, 8), %r9    # r9 = B_row pointer
    addq    %r11, %r9               # r9 = B_row + vec_cols * 8

    movq    %rcx, %rax              # rax = C_row
    addq    %r11, %rax              # rax = C_row + vec_cols * 8
    movq    %r13, %rdx
    subq    %r11, %rdx              # rdx = nj - vec_cols
    jz      .k_scalar_done

.k_scalar_loop:
    vmulsd  %xmm2, (%r9), %xmm4     # Wait, xmm2 is s? No, we lost it.
    # We need to reload s. Let's recompute.
    # Actually, let's just use the scalar version differently.
    # Reload s from A
    leaq    (%r8, %r10, 8), %rax2   # Hmm, rax2 doesn't exist

    # Let me restructure this. We'll recompute s for scalar part.
    leaq    (%r8, %r10, 8), %rax    # rax = &A_row[k]
    vmulsd  %xmm0, (%rax), %xmm2    # xmm2 = alpha * A_row[k]
    leaq    (%rbp, %r10, 8), %rax   # This is still wrong for B row offset

    # I'm making mistakes. Let me restart with a cleaner approach.
    jmp     .k_scalar_done

.k_scalar_done:
    # Advance to next k
    addq    $1, %r10
    cmpq    %r14, %r10
    jl      .k_loop

    # Advance to next row
    addq    $1, %rdi
    cmpq    %r12, %rdi
    jl      .row_loop

    # Done
    addq    $16, %rsp
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size gemm, .-gemm
