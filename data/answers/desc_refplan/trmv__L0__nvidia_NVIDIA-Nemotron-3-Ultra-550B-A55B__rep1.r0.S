#include <x86intrin.h>

.text
.globl trmv
.type trmv, @function
.align 16

trmv:
    /* rdi = n, rsi = L, rdx = x, rcx = y */
    /* Compute stride = 8*n */
    lea     rax, [rdi*8]            # rax = 8*n (row stride in bytes)
    xor     r8, r8                  # r8 = i = 0

.row_loop:
    cmp     r8, rdi                 # if i >= n, exit
    jge     .done

    /* r10 = i + 1 */
    lea     r10, [r8 + 1]
    /* r11 = r10 & -4 (largest multiple of 4 <= i+1) */
    mov     r11, r10
    and     r11, -4

    /* Clear vector accumulator */
    vxorpd  ymm0, ymm0, ymm0

    /* Vectorized part: j = 0; j < r11; j += 4 */
    xor     r9, r9                  # r9 = j = 0
    test    r11, r11
    jz      .scalar_loop            # skip if r11 == 0

.vec_loop:
    /* Load 4 doubles from L[row + 8*j] */
    vmovupd ymm1, [rsi + r9*8]
    /* Load 4 doubles from x[8*j] */
    vmovupd ymm2, [rdx + r9*8]
    /* Multiply and accumulate */
    vmulpd  ymm1, ymm1, ymm2
    vaddpd  ymm0, ymm0, ymm1

    add     r9, 4
    cmp     r9, r11
    jl      .vec_loop

    /* Horizontal reduction of ymm0 to scalar in xmm0 */
    vextractf128 xmm1, ymm0, 1      # high 128 bits
    vaddpd  xmm0, xmm0, xmm1        # add low and high halves
    vhaddpd xmm0, xmm0, xmm0        # horizontal add within 128-bit
    /* Now xmm0[0] = sum of all 4 lanes, xmm0[1] = same */

.scalar_loop:
    /* Scalar part: j from r11 to r8 (inclusive) */
    mov     r9, r11                 # j = r11
    cmp     r9, r8
    jg      .store_result           # if r11 > i, no scalar iterations

.scalar_iter:
    /* Load L[i*n + j] and x[j] */
    movsd   xmm1, [rsi + r9*8]
    movsd   xmm2, [rdx + r9*8]
    mulsd   xmm1, xmm2
    addsd   xmm0, xmm1
    inc     r9
    cmp     r9, r8
    jle     .scalar_iter

.store_result:
    /* Store y[i] = sum */
    movsd   [rcx + r8*8], xmm0

    /* Advance to next row */
    add     rsi, rax                # rsi += 8*n
    inc     r8                      # i++
    jmp     .row_loop

.done:
    vzeroupper
    ret

.size trmv, .-trmv
