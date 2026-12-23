# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Computes C = beta*C + alpha * A * A^T for the lower triangle (j <= i) of the
# n x n matrix C, where A is n x m, both row-major.
#
# System V ABI:  rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# Register usage:
#   rdi : n (loop bound for i)
#   rbx : m (callee-saved)
#   rsi : 8*n (row stride of C in bytes)
#   rdx : i (current row index)
#   rcx : base of A
#   r8  : row i of A
#   r9  : row i of C
#   r10 : row j of A
#   rax : k (dot-product index)
#   r11 : j (column index in current C row)
#   r12 : 8*m (row stride of A in bytes)   (callee-saved)
#   r14 : m & -4 (vectorized length)       (callee-saved)
#   ymm2 : vector accumulator / final scalar dot product
#   ymm3, ymm4 : temporaries
#
# Note: all vector memory accesses go through vmovupd / vmovsd loads into
# registers first, since VEX-encoded arithmetic instructions with memory
# operands would require alignment.

    .text
    .globl syrk
    .type  syrk, @function
syrk:
    push    %rbx
    push    %r12
    push    %r14

    mov     %rsi, %rbx              # rbx = m
    mov     %rdi, %rsi
    shl     $3, %rsi                # rsi = 8*n (C row stride in bytes)
    mov     %rbx, %r12
    shl     $3, %r12                # r12 = 8*m (A row stride in bytes)
    mov     %rbx, %r14
    and     $-4, %r14               # r14 = m & -4 (vector part length)

    mov     %rdx, %r9               # r9 = C (row 0 of C)
    # rcx = A (base, reused to reset r10 for each i)
    xor     %edx, %edx              # rdx = i = 0

.Lrow_loop:                         # for i = 0 .. n-1
    mov     %rcx, %r10              # r10 = A + 0*m  (row j = 0 of A)
    xor     %r11d, %r11d            # r11 = j = 0

.Lcol_loop:                         # for j = 0 .. i   (lower triangle incl. diag)
    vxorps  %ymm2, %ymm2, %ymm2     # zero vector accumulator
    xor     %eax, %eax              # k = 0

    # ---- vectorized part: k = 0 .. (m & -4) - 1, step 4 ----
.Lvec_loop:
    cmp     %r14, %rax
    jae     .Lvec_done
    vmovupd (%r8,%rax,8), %ymm3     # A[i][k..k+3]
    vmovupd (%r10,%rax,8), %ymm4    # A[j][k..k+3]
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    add     $4, %rax
    jmp     .Lvec_loop

.Lvec_done:
    # ---- reduce ymm2 (4 lane sums) to a scalar in xmm2[63:0] ----
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2     # [a+b, c+d]
    vhaddpd %xmm2, %xmm2, %xmm2     # low lane = (a+b)+(c+d) = full sum

    # ---- scalar tail: k = m&-3 .. m-1 ----
.Lsca_loop:
    cmp     %rbx, %rax              # while k < m
    jae     .Lsca_done
    vmovsd  (%r8,%rax,8), %xmm4     # A[i][k]
    vmulsd  (%r10,%rax,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2     # accumulate into low lane
    inc     %rax
    jmp     .Lsca_loop

.Lsca_done:
    # ---- C[i][j] = beta * C[i][j] + alpha * d ----
    vmulsd  (%r9,%r11,8), %xmm1, %xmm4   # beta * C[i][j]
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * d
    vaddsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9,%r11,8)     # store back (only when j <= i)

    add     %r12, %r10              # advance A row-j pointer by 8*m
    inc     %r11                    # j++
    cmp     %rdx, %r11              # j <= i ?
    jbe     .Lcol_loop

    # ---- advance to next row i ----
    add     %rsi, %r9               # C row pointer += 8*n
    add     %r12, %r8               # A row-i pointer += 8*m
    inc     %rdx                    # i++
    cmp     %rdi, %rdx              # i < n ?
    jb      .Lrow_loop

    vzeroupper
    pop     %r14
    pop     %r12
    pop     %rbx
    ret

    .size syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
