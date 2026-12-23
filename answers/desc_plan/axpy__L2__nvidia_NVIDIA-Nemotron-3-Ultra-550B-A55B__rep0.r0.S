/*
 * axpy.s  --  y = a*x + y   (double precision)
 * GNU assembler, AT&T syntax, x86-64 System V ABI.
 * Requires AVX2 / FMA.
 */
#include <sys/asm.h>

.text
.align 16
.globl axpy
.type axpy,@function
axpy:
    /*--------------------------------------------------------------
     * Registers on entry (System V AMD64 ABI)
     *   rdi = n (length, >= 1)
     *   xmm0 = a (scalar)
     *   rsi = x (const double *)
     *   rdx = y (double *)
     *------------------------------------------------------------*/

    /* Broadcast scalar 'a' to all four lanes of ymm0 */
    vbroadcastsd  %xmm0, %ymm0          # ymm0 = {a,a,a,a}

    /* Vector loop count = n / 4 */
    mov     %rdi, %rcx
    shr     $2, %rcx                    # rcx = n >> 2

    /* Remainder = n % 4 (0..3) -- keep in rdi for scalar loop */
    and     $3, %rdi

    /*--------------------------------------------------------------
     * Main vector loop: processes 4 doubles (32 bytes) per iteration
     *------------------------------------------------------------*/
    .p2align 4
.Lvec_loop:
    test    %rcx, %rcx
    jz      .Lscalar_loop

    vmovupd (%rsi), %ymm1               # load 4 x elements
    vmovupd (%rdx), %ymm2               # load 4 y elements
    vfmadd231pd %ymm0, %ymm2, %ymm1     # ymm1 = a*x + y   (FMA)
    vmovupd %ymm1, (%rdx)               # store 4 results

    add     $32, %rsi                   # advance x pointer
    add     $32, %rdx                   # advance y pointer
    dec     %rcx
    jnz     .Lvec_loop

    /*--------------------------------------------------------------
     * Scalar cleanup loop: processes 0..3 remaining elements
     *------------------------------------------------------------*/
.Lscalar_loop:
    test    %rdi, %rdi
    jz      .Ldone

    movsd   (%rsi), %xmm1               # load x[i]
    movsd   (%rdx), %xmm2               # load y[i]
    mulsd   %xmm0, %xmm1                # xmm1 = a * x[i]   (xmm0 still holds scalar a)
    addsd   %xmm2, %xmm1                # xmm1 += y[i]
    movsd   %xmm1, (%rdx)               # store y[i]

    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper                          # clean YMM state for SSE callers
    ret

.size axpy, .-axpy
