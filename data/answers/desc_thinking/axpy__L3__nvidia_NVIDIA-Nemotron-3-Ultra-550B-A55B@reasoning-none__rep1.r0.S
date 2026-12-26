#include <immintrin.h>

.text
.globl axpy
.type axpy, @function
.align 16

axpy:
    /* System V AMD64 calling convention:
     * RDI = n (long)
     * XMM0 = a (double)
     * RSI = x (const double *)
     * RDX = y (double *)
     */

    testq %rdi, %rdi
    jle .Lreturn

    vbroadcastsd %xmm0, %ymm0          # broadcast scalar 'a' to all 4 lanes of YMM0

    movq %rdi, %rcx                    # copy n to RCX for loop counter
    andq $-4, %rcx                     # RCX = n & ~3 (largest multiple of 4 <= n)
    je .Ltail                          # if n < 4, skip vector loop

    # Align pointers for aligned loads/stores if beneficial (optional)
    # Here we just use unaligned vector instructions which are safe for any alignment

.Lvector_loop:
    vmovupd (%rsi), %ymm1              # load 4 doubles from x
    vfmadd231pd (%rdx), %ymm0, %ymm1   # y = y + a*x (FMA: y + a*x)
    vmovupd %ymm1, (%rdx)              # store 4 doubles to y

    addq $32, %rsi                     # advance x by 4*8 bytes
    addq $32, %rdx                     # advance y by 4*8 bytes
    subq $4, %rcx                      # decrement counter by 4
    jne .Lvector_loop

.Ltail:
    # Handle remaining 1-3 elements with scalar code
    movq %rdi, %rcx                    # restore original n
    andq $3, %rcx                      # RCX = n % 4
    je .Lreturn

    # Move scalar 'a' to XMM0 for scalar operations
    vextractf128 $0, %ymm0, %xmm0

.Lscalar_loop:
    vmovsd (%rsi), %xmm1               # load x[i]
    vfmadd231sd (%rdx), %xmm0, %xmm1   # y[i] = y[i] + a*x[i]
    vmovsd %xmm1, (%rdx)               # store y[i]

    addq $8, %rsi
    addq $8, %rdx
    decq %rcx
    jne .Lscalar_loop

.Lreturn:
    vzeroupper                         # clean up YMM state for legacy SSE code
    ret

.size axpy, .-axpy
