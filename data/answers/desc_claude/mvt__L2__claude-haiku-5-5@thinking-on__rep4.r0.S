/* void mvt(long n, double *x1, double *x2, const double *y_1,
 *          const double *y_2, const double *A)
 *
 * x1 += A * y_1
 * x2 += A^T * y_2
 *
 * Single pass over A, row by row. For row i:
 *   x1[i] += sum_j A[i][j] * y_1[j]
 *   x2[j] += y_2[i] * A[i][j]      for all j
 *
 * Register use (System V):
 *   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A (row pointer)
 *   rax = i, r10 = j, r11 = n & ~1 (vector limit)
 */

    .text
    .globl mvt
    .type  mvt, @function

mvt:
    test    %rdi, %rdi
    jle     9f                  # n <= 0: nothing to do

    xor     %eax, %eax          # i = 0
    mov     %rdi, %r11
    and     $-2, %r11           # r11 = n rounded down to even

.Lrow:
    /* t = y_2[i], broadcast to both lanes of xmm6 */
    movsd   (%r8, %rax, 8), %xmm6
    unpcklpd %xmm6, %xmm6

    xorpd   %xmm4, %xmm4        # vector accumulator for dot product
    xor     %r10d, %r10d        # j = 0

.Lvec:
    cmp     %r11, %r10
    jae     .Lvecend

    movupd  (%r9, %r10, 8), %xmm0    # a = A[i][j..j+1]
    movupd  (%rcx, %r10, 8), %xmm1   # y_1[j..j+1]
    mulpd   %xmm0, %xmm1
    addpd   %xmm1, %xmm4             # acc += a * y_1

    movapd  %xmm6, %xmm3
    mulpd   %xmm0, %xmm3             # t * a
    movupd  (%rdx, %r10, 8), %xmm2   # x2[j..j+1]
    addpd   %xmm3, %xmm2
    movupd  %xmm2, (%rdx, %r10, 8)

    add     $2, %r10
    jmp     .Lvec

.Lvecend:
    haddpd  %xmm4, %xmm4             # low lane = sum of both lanes
    cmp     %rdi, %r10
    jae     .Lrowend                 # no tail element (n even)

    /* scalar tail: j = n-1 */
    movsd   (%r9, %r10, 8), %xmm0
    movsd   (%rcx, %r10, 8), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm4

    movapd  %xmm6, %xmm3
    mulsd   %xmm0, %xmm3
    movsd   (%rdx, %r10, 8), %xmm2
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%rdx, %r10, 8)

.Lrowend:
    /* x1[i] += acc */
    movsd   (%rsi, %rax, 8), %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%rsi, %rax, 8)

    /* advance row pointer: r9 += n * 8 */
    lea     (%r9, %rdi, 8), %r9

    inc     %rax
    cmp     %rdi, %rax
    jb      .Lrow

9:
    ret

    .size mvt, .-mvt

    .section .note.GNU-stack, "", @progbits
