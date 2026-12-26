#include <asm/asm.h>
#include <asm/unistd.h>

.section .text
.balign 32
.type gesummv, @function
.globl gesummv

gesummv:
    /* rdi = n
       xmm0 = alpha
       xmm1 = beta
       rsi = A
       rdx = B
       rcx = tmp
       r8  = x
       r9  = y
    */

    /* Broadcast alpha and beta to full YMM registers */
    vbroadcastsd   ymm0, xmm0          # ymm0 = alpha
    vbroadcastsd   ymm1, xmm1          # ymm1 = beta

    /* n_vec = n & ~3 (multiple of 4) */
    mov            rax, rdi
    and            rax, -4

    /* Row index i = 0 */
    xor            r10, r10            # i

.row_loop:
    cmp            r10, rdi
    jge            .end_row_loop

    /* Compute byte offset for row i: i * n * 8 */
    mov            r11, r10            # copy i
    imul           r11, rdi            # i * n
    shl            r11, 3              # i * n * 8

    /* Zero accumulators for A·x and B·x */
    vxorpd         ymm2, ymm2, ymm2    # sumA
    vxorpd         ymm3, ymm3, ymm3    # sumB

    /* Vectorized inner loop (j = 0; j < n_vec; j += 4) */
    xor            r12, r12            # j
.vec_loop:
    cmp            r12, rax
    jge            .vec_done

    /* Load A[i, j:j+3], B[i, j:j+3], x[j:j+3] */
    vmovupd        ymm4, [rsi + r11 + r12*8]   # A row
    vmovupd        ymm5, [rdx + r11 + r12*8]   # B row
    vmovupd        ymm6, [r8  + r12*8]         # x vector

    /* FMA: sumA += A * x; sumB += B * x */
    vfmadd231pd    ymm2, ymm6, ymm4
    vfmadd231pd    ymm3, ymm6, ymm5

    add            r12, 4
    jmp            .vec_loop

.vec_done:
    /* Scalar tail for remaining 0..3 elements */
    cmp            r12, rdi
    jge            .hsum

    /* Use scalar registers for tail */
.tail_loop:
    vmovsd         xmm4, [rsi + r11 + r12*8]   # A[i,j]
    vmovsd         xmm5, [rdx + r11 + r12*8]   # B[i,j]
    vmovsd         xmm6, [r8  + r12*8]         # x[j]

    vmulsd         xmm4, xmm4, xmm6            # A*x
    vmulsd         xmm5, xmm5, xmm6            # B*x

    vaddsd         xmm2, xmm2, xmm4            # accumulate low 64 bits of ymm2
    vaddsd         xmm3, xmm3, xmm5            # accumulate low 64 bits of ymm3

    inc            r12
    cmp            r12, rdi
    jl             .tail_loop

.hsum:
    /* Horizontal sum of ymm2 (sumA) */
    vextractf128   xmm4, ymm2, 1
    vaddpd         xmm2, xmm2, xmm4
    vhaddpd        xmm2, xmm2, xmm2            # sumA in xmm2[0]

    /* Horizontal sum of ymm3 (sumB) */
    vextractf128   xmm4, ymm3, 1
    vaddpd         xmm3, xmm3, xmm4
    vhaddpd        xmm3, xmm3, xmm3            # sumB in xmm3[0]

    /* tmp[i] = sumA */
    vmovsd         [rcx + r10*8], xmm2

    /* y[i] = alpha * sumA + beta * sumB */
    mulsd          xmm2, xmm0                  # alpha * sumA
    mulsd          xmm3, xmm1                  # beta * sumB
    addsd          xmm2, xmm3
    vmovsd         [r9 + r10*8], xmm2

    /* Next row */
    inc            r10
    jmp            .row_loop

.end_row_loop:
    ret

.size gesummv, .-gesummv
