/*
 * gesummv implementation for x86-64 with AVX2
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 */
#include <sys/asm.h>

.text
.global gesummv
.type gesummv, @function
.align 16

gesummv:
    /* ---- Prologue --------------------------------------------------- */
    push    %rbx                    # save callee-saved, stack 16-byte aligned

    /* Arguments (System V AMD64):
       rdi = n
       xmm0 = alpha
       xmm1 = beta
       rsi = A
       rdx = B
       rcx = tmp
       r8  = x
       r9  = y
    */

    mov     %rdi, %rax              # rax = n (will be used as loop limit)
    lea     (%rdi,%rdi,4), %r11     # r11 = n * 5? Wait: we need row stride in bytes = n * 8.
    shl     $3, %r11                # r11 = n * 8  (row stride in bytes)

    mov     %rdi, %rbx
    and     $-4, %rbx               # rbx = n_vec = n & ~3  (multiple of 4)

    xor     %r10, %r10              # r10 = i = 0

    /* Row pointers for A and B start at base addresses */
    /* rsi already = A, rdx already = B */

.outer_loop:
    /* Zero vector accumulators for tmp[i] and y[i] */
    vxorpd  %ymm2, %ymm2, %ymm2     # ymm2 = tmp_vec (4 doubles)
    vxorpd  %ymm3, %ymm3, %ymm3     # ymm3 = y_vec   (4 doubles)

    xor     %rax, %rax              # rax = j = 0

.vec_loop:
    cmp     %rbx, %rax
    jge     .vec_done

    /* Load 4 doubles from A[i][j] */
    vmovupd (%rsi,%rax,8), %ymm4    # ymm4 = A_row[j:j+3]
    /* Load 4 doubles from B[i][j] */
    vmovupd (%rdx,%rax,8), %ymm5    # ymm5 = B_row[j:j+3]
    /* Load 4 doubles from x[j] */
    vmovupd (%r8,%rax,8), %ymm6     # ymm6 = x[j:j+3]

    /* tmp_vec += A_row * x */
    vmulpd  %ymm6, %ymm4, %ymm4     # ymm4 = A_row * x
    vaddpd  %ymm4, %ymm2, %ymm2     # ymm2 += ymm4

    /* y_vec += B_row * x */
    vmulpd  %ymm6, %ymm5, %ymm5     # ymm5 = B_row * x
    vaddpd  %ymm5, %ymm3, %ymm3     # ymm3 += ymm5

    add     $4, %rax
    jmp     .vec_loop

.vec_done:
    /* Horizontal reduction of ymm2 (tmp_vec) to scalar in xmm4 */
    vextractf128 $1, %ymm2, %xmm6   # xmm6 = high 128 bits of ymm2
    vaddpd  %xmm6, %xmm2, %xmm2     # xmm2 = low + high
    vhaddpd %xmm2, %xmm2, %xmm2     # xmm2[0] = sum of all 4
    vmovsd  %xmm2, %xmm4            # xmm4 = tmp_val

    /* Horizontal reduction of ymm3 (y_vec) to scalar in xmm5 */
    vextractf128 $1, %ymm3, %xmm6
    vaddpd  %xmm6, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    vmovsd  %xmm3, %xmm5            # xmm5 = y_val

    /* ---- Scalar tail loop for remaining j (n_vec .. n-1) ---- */
.tail_loop:
    cmp     %rdi, %rax              # compare j with n
    jge     .tail_done

    /* tmp_val += A[i][j] * x[j] */
    movsd   (%rsi,%rax,8), %xmm6
    mulsd   (%r8,%rax,8), %xmm6
    addsd   %xmm6, %xmm4

    /* y_val += B[i][j] * x[j] */
    movsd   (%rdx,%rax,8), %xmm6
    mulsd   (%r8,%rax,8), %xmm6
    addsd   %xmm6, %xmm5

    inc     %rax
    jmp     .tail_loop

.tail_done:
    /* Store tmp[i] = tmp_val */
    movsd   %xmm4, (%rcx,%r10,8)

    /* y[i] = alpha * tmp_val + beta * y_val */
    mulsd   %xmm0, %xmm4            # xmm4 = alpha * tmp_val
    mulsd   %xmm1, %xmm5            # xmm5 = beta * y_val
    addsd   %xmm5, %xmm4            # xmm4 = alpha*tmp + beta*y
    movsd   %xmm4, (%r9,%r10,8)     # store y[i]

    /* Advance to next row */
    add     %r11, %rsi              # A += row_stride
    add     %r11, %rdx              # B += row_stride

    inc     %r10                    # i++
    cmp     %r10, %rdi
    jg      .outer_loop

    /* ---- Epilogue --------------------------------------------------- */
    pop     %rbx
    ret

.size gesummv, .-gesummv
