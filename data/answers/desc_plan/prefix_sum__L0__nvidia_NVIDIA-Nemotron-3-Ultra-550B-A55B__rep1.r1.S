/* prefix_sum.S - AVX2 implementation of prefix sum */
#include <linux/errno.h>

.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    /* Arguments (System V AMD64 ABI):
     *   RDI = n (long)
     *   RSI = a (const long*)
     *   RDX = out (long*)
     *
     * Caller-saved registers used: RAX, RCX, R8, R9, R10, R11
     *                            XMM0-XMM15, YMM0-YMM15
     * No callee-saved registers used.
     */

    /* ---- Setup ------------------------------------------------------ */
    movq    %rdi, %rax          # rax = n
    shrq    $2, %rax            # rax = n / 4 (number of 4-element chunks)
    movq    %rax, %rcx          # rcx = chunk counter
    andq    $3, %rdi            # rdi = n % 4 (remainder)
    movq    %rdi, %r8           # r8 = remainder counter
    xorq    %rax, %rax          # rax = running prefix sum (scalar), initially 0
    movq    %rdx, %rdi          # rdi = output pointer (out)
    /* rsi already = input pointer (a) */

    /* ---- Vector loop (AVX2, 4 elements per iteration) --------------- */
    testq   %rcx, %rcx
    jz      .L_scalar_loop

.L_vector_loop:
    vmovdqu (%rsi), %ymm0       # load 4 elements (32 bytes) from a

    /* Inclusive prefix scan of 4 elements inside ymm0:
     * ymm0 = [a0, a1, a2, a3] -> [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3] */
    vextracti128 $1, %ymm0, %xmm2        # xmm2 = high 128 bits (a2, a3)
    vmovdqa      %xmm0, %xmm3            # xmm3 = low 128 bits (a0, a1)
    vpslldq      $8, %xmm3, %xmm1        # xmm1 = [0, a0]
    vpaddq       %xmm1, %xmm3, %xmm3     # xmm3 = [a0, a0+a1]
    vpermq       $0xFF, %xmm3, %xmm1     # xmm1 = broadcast high qword (a0+a1)
    vpaddq       %xmm1, %xmm2, %xmm2     # xmm2 = [a2+a0+a1, a3+a0+a1]
    vpslldq      $8, %xmm2, %xmm1        # xmm1 = [0, a2+a0+a1]
    vpaddq       %xmm1, %xmm2, %xmm2     # xmm2 = [a0+a1+a2, a0+a1+a2+a3]
    vinserti128  $1, %xmm2, %ymm0, %ymm0 # ymm0 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    /* Add running sum to all 4 lanes */
    vpbroadcastq %rax, %ymm1             # broadcast running sum
    vpaddq       %ymm1, %ymm0, %ymm0     # add running sum to each element

    /* Store results */
    vmovdqu %ymm0, (%rdi)                # store 4 prefix sums to out

    /* Extract new running sum (last element of ymm0) */
    vextracti128 $1, %ymm0, %xmm2        # xmm2 = high 128 bits (sum2, sum3)
    vextractq    $1, %xmm2, %rax         # rax = sum3 (new running total)

    /* Advance pointers */
    addq    $32, %rsi                    # a += 4 elements
    addq    $32, %rdi                    # out += 4 elements

    decq    %rcx
    jnz     .L_vector_loop

    /* ---- Scalar remainder loop (0-3 elements) ----------------------- */
.L_scalar_loop:
    testq   %r8, %r8
    jz      .L_done

.L_scalar_iter:
    movq    (%rsi), %r9                  # load next element
    addq    %r9, %rax                    # update running sum
    movq    %rax, (%rdi)                 # store prefix sum
    addq    $8, %rsi                     # a += 1 element
    addq    $8, %rdi                     # out += 1 element
    decq    %r8
    jnz     .L_scalar_iter

.L_done:
    ret

.size prefix_sum, .-prefix_sum
