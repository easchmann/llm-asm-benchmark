/* gesummv: y = alpha * A x + beta * B x
 *
 * System V AMD64 calling convention:
 *   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B,
 *   rcx = tmp (scratch, unused here), r8 = x, r9 = y
 *
 * Strategy: for each row i of A and B, compute
 *   sumA = sum_j A[i*n+j] * x[j]
 *   sumB = sum_j B[i*n+j] * x[j]
 * and store y[i] = alpha*sumA + beta*sumB.
 *
 * Since A and B are walked strictly linearly (row-major, j innermost),
 * the row pointers rsi/rdx simply advance by one double per iteration
 * across the whole matrix; no nested pointer reset is needed.
 *
 * Register usage:
 *   rbx = n            (callee-saved, pushed)
 *   r11 = outer loop countdown
 *   rsi = running pointer into A
 *   rdx = running pointer into B
 *   r8  = x (base pointer, indexed by j)
 *   r9  = running pointer into y
 *   rcx = j (inner loop index)
 *   xmm0 = alpha, xmm1 = beta
 *   xmm4 = sumA, xmm5 = sumB
 *   xmm2 = x[j], xmm3 = scratch copy of x[j]
 */

    .text
    .globl  gesummv
    .type   gesummv, @function
gesummv:
    pushq   %rbx
    movq    %rdi, %rbx              # rbx = n (needed as inner loop bound)
    movq    %rdi, %r11              # r11 = outer loop countdown = n

.Louter_loop:
    pxor    %xmm4, %xmm4            # sumA = 0.0
    pxor    %xmm5, %xmm5            # sumB = 0.0
    xorl    %ecx, %ecx              # j = 0

.Linner_loop:
    movsd   (%r8,%rcx,8), %xmm2     # xmm2 = x[j]
    movapd  %xmm2, %xmm3            # xmm3 = x[j] (copy for the B product)
    mulsd   (%rsi), %xmm2           # xmm2 = x[j] * A[i*n+j]
    addsd   %xmm2, %xmm4            # sumA += xmm2
    mulsd   (%rdx), %xmm3           # xmm3 = x[j] * B[i*n+j]
    addsd   %xmm3, %xmm5            # sumB += xmm3

    addq    $8, %rsi                # advance A pointer (linear walk)
    addq    $8, %rdx                # advance B pointer (linear walk)
    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .Linner_loop

    # y[i] = alpha * sumA + beta * sumB
    mulsd   %xmm0, %xmm4            # alpha * sumA
    mulsd   %xmm1, %xmm5            # beta  * sumB
    addsd   %xmm5, %xmm4
    movsd   %xmm4, (%r9)            # store y[i]
    addq    $8, %r9                 # advance y pointer

    decq    %r11
    jne     .Louter_loop

    popq    %rbx
    ret
    .size   gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
