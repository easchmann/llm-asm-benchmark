.section .text
.globl trmm
.type trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
# Computes B = alpha * A^T * B, where A is m x m unit lower triangular (stored row-major),
# B is m x n (row-major, overwritten). A and B do not overlap.
# System V AMD64 ABI: m=rdi, n=rsi, alpha=xmm0, A=rdx, B=rcx

trmm:
    # Save callee-saved registers we will use
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Broadcast alpha to xmm5 (two lanes) using SSE2
    movsd   %xmm0, %xmm5          # alpha in low 64 bits
    unpcklpd %xmm5, %xmm5         # duplicate low 64 bits to high 64 bits

    # r14 = row_stride_B = n * 8
    movq    %rsi, %r14
    shlq    $3, %r14

    # r15 = row_stride_A = m * 8
    movq    %rdi, %r15
    shlq    $3, %r15

    # r13 = vec_limit_offset = (n & ~1) * 8  (process 2 doubles per iteration)
    movq    %rsi, %r13
    andq    $-2, %r13
    shlq    $3, %r13

    # r10 = current row of B (row_k_B)
    # r11 = current row of A (row_k_A)
    movq    %rcx, %r10        # B base
    movq    %rdx, %r11        # A base

    # r8 = k (outer loop index)
    xorq    %r8, %r8

.outer_loop:
    # --- Scale row_k_B by alpha ---
    xorq    %rax, %rax        # offset = 0

.scale_vec_loop:
    cmpq    %r13, %rax
    jge     .scale_rem_loop
    movupd  (%r10,%rax), %xmm1
    mulpd   %xmm5, %xmm1
    movupd  %xmm1, (%r10,%rax)
    addq    $16, %rax
    jmp     .scale_vec_loop

.scale_rem_loop:
    cmpq    %r14, %rax
    jge     .scale_done
    movsd   (%r10,%rax), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%r10,%rax)
    addq    $8, %rax
    jmp     .scale_rem_loop

.scale_done:

    # --- Inner loop: for i = 0 to k-1 ---
    testq   %r8, %r8
    jz      .inner_done       # k == 0, no inner iterations
    xorq    %r9, %r9          # i = 0

.inner_loop:
    # Load A[k][i] and broadcast to xmm3 (two lanes) using SSE2
    movsd   (%r11,%r9,8), %xmm3   # load low 64 bits
    unpcklpd %xmm3, %xmm3         # duplicate to high 64 bits

    # Compute row_i_B = B + i * row_stride_B
    imulq   %r14, %r9, %r12   # %r12 = i * (n*8)
    addq    %rcx, %r12        # %r12 = row_i_B

    # Vector update loop (2 doubles per iteration)
    xorq    %rax, %rax        # offset = 0

.update_vec_loop:
    cmpq    %r13, %rax
    jge     .update_rem_loop
    movupd  (%r10,%rax), %xmm1        # load B[k] chunk (2 doubles)
    movupd  (%r12,%rax), %xmm2        # load B[i] chunk
    mulpd   %xmm3, %xmm1              # %xmm1 = A[k][i] * B[k] chunk
    addpd   %xmm1, %xmm2              # %xmm2 += %xmm1
    movupd  %xmm2, (%r12,%rax)        # store back to B[i]
    addq    $16, %rax
    jmp     .update_vec_loop

.update_rem_loop:
    cmpq    %r14, %rax
    jge     .update_done
    movsd   (%r10,%rax), %xmm1        # load B[k] scalar
    movsd   (%r12,%rax), %xmm2        # load B[i] scalar
    mulsd   %xmm3, %xmm1              # %xmm1 = A[k][i] * B[k]
    addsd   %xmm1, %xmm2              # %xmm2 += %xmm1
    movsd   %xmm2, (%r12,%rax)        # store back
    addq    $8, %rax
    jmp     .update_rem_loop

.update_done:
    incq    %r9
    cmpq    %r8, %r9
    jne     .inner_loop

.inner_done:
    # Advance to next row
    addq    %r14, %r10        # row_k_B += n*8
    addq    %r15, %r11        # row_k_A += m*8
    incq    %r8
    cmpq    %rdi, %r8
    jne     .outer_loop

    # Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

.size trmm, .-trmm
