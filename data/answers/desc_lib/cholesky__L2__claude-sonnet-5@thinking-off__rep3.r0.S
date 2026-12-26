# long cholesky(long n, double *A)
#
# Computes in-place Cholesky decomposition A = L L^T of a symmetric
# positive definite matrix stored row-major (n x n), using only the
# lower triangle (i >= j) of A as input.
#
# On success, overwrites the lower triangle of A with L and returns 0.
# If the leading (k+1)x(k+1) submatrix is not positive definite for
# the smallest such k, returns k+1.
#
# Algorithm (classic column-based Cholesky-Banachiewicz, computing row
# by row):
#   for i in 0..n-1:
#     for j in 0..i:
#       s = A[i*n+j] - sum_{k=0}^{j-1} A[i*n+k]*A[j*n+k]
#       if j < i:
#         A[i*n+j] = s / A[j*n+j]
#       else: # j == i
#         if s <= 0: return i+1
#         A[i*n+i] = sqrt(s)
#
# Registers:
#   rdi = n (saved to r12)
#   rsi = A (saved to r13)
#   r14 = i
#   r15 = j
#   rbx = k (inner loop)
#
# We use xmm0 for accumulation of the dot product.

    .text
    .globl cholesky
    .type cholesky, @function

cholesky:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12        # r12 = n
    mov     %rsi, %r13        # r13 = A

    xor     %r14, %r14        # i = 0

.row_loop:
    cmp     %r12, %r14
    jge     .success          # if i >= n, done

    xor     %r15, %r15        # j = 0

.col_loop:
    cmp     %r14, %r15
    jg      .row_done         # if j > i, row done

    # compute address of A[i*n+j] = A + (i*n+j)*8
    mov     %r14, %rax
    imul    %r12, %rax        # rax = i*n
    add     %r15, %rax        # rax = i*n+j
    lea     (%r13,%rax,8), %r9   # r9 = &A[i*n+j]

    movsd   (%r9), %xmm0      # xmm0 = A[i*n+j]

    # base addresses of row i and row j
    mov     %r14, %r8
    imul    %r12, %r8         # r8 = i*n
    lea     (%r13,%r8,8), %r10  # r10 = &A[i*n+0]  (row i base)

    mov     %r15, %r11
    imul    %r12, %r11        # r11 = j*n
    lea     (%r13,%r11,8), %rcx # rcx = &A[j*n+0]  (row j base)

    xor     %rbx, %rbx        # k = 0

    # We'll accumulate sum in xmm1, using vectorized loop of 4 doubles
    vxorpd  %ymm1, %ymm1, %ymm1

.dot_loop_vec:
    mov     %r15, %rdx
    sub     %rbx, %rdx
    cmp     $4, %rdx
    jl      .dot_loop_scalar

    vmovupd (%r10,%rbx,8), %ymm2
    vmovupd (%rcx,%rbx,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    add     $4, %rbx
    jmp     .dot_loop_vec

.dot_loop_scalar:
    cmp     %r15, %rbx
    jge     .dot_reduce

    movsd   (%r10,%rbx,8), %xmm2
    movsd   (%rcx,%rbx,8), %xmm3
    mulsd   %xmm3, %xmm2
    # add scalar into low lane of ymm1 accumulator via xmm
    vmovsd  %xmm1, %xmm1, %xmm4   # keep low lane
    addsd   %xmm2, %xmm4
    vmovsd  %xmm4, %xmm1, %xmm1
    inc     %rbx
    jmp     .dot_loop_scalar

.dot_reduce:
    # horizontal sum of ymm1 (4 doubles) into xmm1 scalar
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1   # xmm1[0..1] = low2 + high2
    vhaddpd %xmm1, %xmm1, %xmm1   # xmm1[0] = sum of both lanes

    subsd   %xmm1, %xmm0          # xmm0 = A[i*n+j] - sum

    cmp     %r14, %r15
    je      .diag_case

    # off-diagonal: divide by A[j*n+j]
    mov     %r15, %rax
    imul    %r12, %rax
    add     %r15, %rax
    lea     (%r13,%rax,8), %rdx    # &A[j*n+j]
    movsd   (%rdx), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, (%r9)
    jmp     .col_next

.diag_case:
    # xmm0 holds s; must be > 0
    vxorpd  %xmm1, %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jbe     .fail

    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r9)
    # fallthrough to col_next

.col_next:
    inc     %r15
    jmp     .col_loop

.row_done:
    inc     %r14
    jmp     .row_loop

.success:
    xor     %rax, %rax
    jmp     .done

.fail:
    lea     1(%r14), %rax     # return i+1

.done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size cholesky, .-cholesky
