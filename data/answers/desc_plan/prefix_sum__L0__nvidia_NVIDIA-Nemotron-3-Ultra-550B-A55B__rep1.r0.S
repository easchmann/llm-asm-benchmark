/* prefix_sum.S - AVX2 implementation of prefix sum */
#include <linux/errno.h>

.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    /* Arguments:
     *   RDI = n (long)
     *   RSI = a (const long*)
     *   RDX = out (long*)
     *
     * Caller-saved registers used: RAX, RCX, R8, R9, R10, R11
     *                            XMM0-XMM15, YMM0-YMM15
     * No callee-saved registers used.
     */

    /* ---- Setup ------------------------------------------------------ */
    mov     rax, rdi          # rax = n
    shr     rax, 2            # rax = n / 4 (number of 4-element chunks)
    mov     rcx, rax          # rcx = chunk counter
    and     rdi, 3            # rdi = n % 4 (remainder)
    mov     r8, rdi           # r8 = remainder counter
    xor     rax, rax          # rax = running prefix sum (scalar), initially 0
    mov     rdi, rdx          # rdi = output pointer (out)
    /* rsi already = input pointer (a) */

    /* ---- Vector loop (AVX2, 4 elements per iteration) --------------- */
    test    rcx, rcx
    jz      .L_scalar_loop

.L_vector_loop:
    vmovdqu ymm0, [rsi]       # load 4 elements (32 bytes) from a

    /* Inclusive prefix scan of 4 elements inside ymm0:
     * ymm0 = [a0, a1, a2, a3] -> [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3] */
    vextracti128 xmm2, ymm0, 1        # xmm2 = high 128 bits (a2, a3)
    vmovdqa    xmm3, xmm0             # xmm3 = low 128 bits (a0, a1)
    vpslldq    xmm1, xmm3, 8          # xmm1 = [0, a0]
    vpaddq     xmm3, xmm3, xmm1       # xmm3 = [a0, a0+a1]
    vpermq     xmm1, xmm3, 0xFF       # xmm1 = broadcast high qword (a0+a1)
    vpaddq     xmm2, xmm2, xmm1       # xmm2 = [a2+a0+a1, a3+a0+a1]
    vpslldq    xmm1, xmm2, 8          # xmm1 = [0, a2+a0+a1]
    vpaddq     xmm2, xmm2, xmm1       # xmm2 = [a0+a1+a2, a0+a1+a2+a3]
    vinserti128 ymm0, ymm0, xmm2, 1   # ymm0 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    /* Add running sum to all 4 lanes */
    vpbroadcastq ymm1, rax            # broadcast running sum
    vpaddq       ymm0, ymm0, ymm1     # add running sum to each element

    /* Store results */
    vmovdqu [rdi], ymm0               # store 4 prefix sums to out

    /* Extract new running sum (last element of ymm0) */
    vextracti128 xmm2, ymm0, 1        # xmm2 = high 128 bits (sum2, sum3)
    vextractq    rax, xmm2, 1         # rax = sum3 (new running total)

    /* Advance pointers */
    add     rsi, 32                   # a += 4 elements
    add     rdi, 32                   # out += 4 elements

    dec     rcx
    jnz     .L_vector_loop

    /* ---- Scalar remainder loop (0-3 elements) ----------------------- */
.L_scalar_loop:
    test    r8, r8
    jz      .L_done

.L_scalar_iter:
    mov     r9, [rsi]                 # load next element
    add     rax, r9                   # update running sum
    mov     [rdi], rax                # store prefix sum
    add     rsi, 8                    # a += 1 element
    add     rdi, 8                    # out += 1 element
    dec     r8
    jnz     .L_scalar_iter

.L_done:
    ret

.size prefix_sum, .-prefix_sum
