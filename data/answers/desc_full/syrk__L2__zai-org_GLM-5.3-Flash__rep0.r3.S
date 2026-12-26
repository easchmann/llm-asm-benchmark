# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Computes C = alpha * A * A^T + beta * C on the lower triangle (j <= i)
# of the n x n matrix C.  A is n x m, row-major.  Entries of C above the
# diagonal are left unchanged.
#
# System V AMD64: rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta,
#                 rdx = C, rcx = A.
#
# For every row i and every column j <= i this computes the dot product
# of row i of A with row j of A, then writes
#     C[i][j] = alpha * dot + beta * C[i][j].
#
# r12 is callee-saved, so it is pushed/popped around the routine.
# No calls are made, so the stack stays 16-byte aligned implicitly
# handled by the single push (misaligns by 8, which is fine since no
# alignment assumption is needed inside).

    .text
    .globl syrk
    .type syrk, @function
syrk:
    push   %r12                     # save callee-saved register
    xor    %r8d, %r8d               # r8  = i = 0
    mov    %rdx, %r10               # r10 -> current row of C
    mov    %rcx, %r11               # r11 -> current row of A (row i)
    # rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rcx = A (base, untouched)

.Li_loop:                            # over rows i = 0 .. n-1
    xor    %r9d, %r9d               # r9 = j = 0 (runs 0 .. i inclusive)
    mov    %rcx, %r12               # r12 -> A row j, starting at row 0

.Lj_loop:
    pxor   %xmm2, %xmm2             # xmm2 = accumulator, 0.0
    xor    %eax, %eax               # rax = k = 0

.Lk_loop:                            # dot product A[i] . A[j]
    cmp    %rsi, %rax               # k < m ?
    jae    .Ldot_done
    movsd  (%r11,%rax,8), %xmm3     # A[i][k]
    movsd  (%r12,%rax,8), %xmm4     # A[j][k]
    mulsd  %xmm4, %xmm3             # A[i][k] * A[j][k]
    addsd  %xmm3, %xmm2             # acc += product
    inc    %rax
    jmp    .Lk_loop

.Ldot_done:
    mulsd  %xmm0, %xmm2             # xmm2 = alpha * dot

    movsd  (%r10,%r9,8), %xmm3      # xmm3 = C[i][j]
    mulsd  %xmm1, %xmm3             # xmm3 = beta * C[i][j]
    addsd  %xmm3, %xmm2             # xmm2 = alpha*dot + beta*C[i][j]
    movsd  %xmm2, (%r10,%r9,8)      # C[i][j] = result

    inc    %r9                      # j++
    lea    (%r12,%rsi,8), %r12      # A row j pointer += m doubles
    cmp    %r8, %r9
    jbe    .Lj_loop                 # continue while j <= i

    # advance to next row
    lea    (%r10,%rdi,8), %r10      # C row pointer += n doubles
    lea    (%r11,%rsi,8), %r11      # A row i pointer += m doubles
    inc    %r8
    cmp    %rdi, %r8
    jb     .Li_loop

    pop    %r12                     # restore callee-saved register
    ret
    .size syrk, .-syrk
