/* prefix_sum.S - AVX2 implementation of inclusive prefix sum for int64 arrays */
/* GNU assembler, AT&T syntax, x86-64 Linux, System V ABI */

#include <linux/unistd.h>

.text
.p2align 4
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    /* Arguments:
     *   RDI = n (number of elements, >= 1)
     *   RSI = a (const long * input)
     *   RDX = out (long * output)
     */

    /* --- Setup -------------------------------------------------------- */
    mov     %rdi, %rcx            /* RCX = n */
    shr     $2, %rcx              /* RCX = n / 4  (vector loop count) */
    mov     %rdi, %r8
    and     $3, %r8               /* R8  = n % 4  (scalar tail count) */
    xor     %rax, %rax            /* RAX = running prefix sum (s = 0) */

    test    %rcx, %rcx
    jz      .Ltail_loop           /* Skip vector loop if n < 4 */

    /* --- Vector loop (4 elements per iteration, AVX2) ----------------- */
    .p2align 4
.Lvector_loop:
    /* Load 4 elements (32 bytes) from input */
    vmovdqu (%rsi), %ymm0

    /* Split into two 128-bit lanes */
    vextracti128 $1, %ymm0, %xmm2     /* XMM2 = high lane (elements 2,3) */
    /* Low lane is already in %xmm0 */

    /* Inclusive scan of low lane (2 elements) */
    vmovdqa   %xmm0, %xmm1            /* Copy low lane */
    vpslldq   $8, %xmm1, %xmm1        /* Shift left 8 bytes: [0, elem0] */
    vpaddq    %xmm0, %xmm1, %xmm1     /* Add original: [elem0, elem0+elem1] */

    /* Inclusive scan of high lane (2 elements) */
    vmovdqa   %xmm2, %xmm3            /* Copy high lane */
    vpslldq   $8, %xmm3, %xmm3        /* Shift left 8 bytes: [0, elem2] */
    vpaddq    %xmm2, %xmm3, %xmm3     /* Add original: [elem2, elem2+elem3] */

    /* Propagate sum of low lane (elem0+elem1) into high lane */
    vpunpckhqdq %xmm1, %xmm1, %xmm4   /* Broadcast high qword of xmm1 -> [sum01, sum01] */
    vpaddq    %xmm4, %xmm3, %xmm3     /* High lane becomes [sum01+elem2, sum01+elem2+elem3] */

    /* Recombine scanned lanes into YMM1 */
    vinserti128 $0, %xmm1, %ymm0, %ymm1   /* Low 128 = scanned low lane */
    vinserti128 $1, %xmm3, %ymm1, %ymm1   /* High 128 = scanned high lane */

    /* Add running prefix sum (RAX) to all four lanes */
    vmovq     %rax, %xmm0             /* Move running sum to XMM register */
    vpbroadcastq %xmm0, %ymm2         /* Broadcast to all 4 qwords of YMM2 */
    vpaddq    %ymm2, %ymm1, %ymm1     /* Add running sum to local prefix sums */

    /* Store result */
    vmovdqu %ymm1, (%rdx)

    /* Update running sum with last element of this block (index 3) */
    vextracti128 $1, %ymm1, %xmm3     /* Extract high lane */
    vpextrq      $1, %xmm3, %rax      /* Extract high qword (element 3) -> RAX */

    /* Advance pointers and loop */
    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jnz     .Lvector_loop

    /* --- Scalar tail loop (0..3 elements) ----------------------------- */
.Ltail_loop:
    test    %r8, %r8
    jz      .Ldone

    .p2align 4
.Ltail_iter:
    mov     (%rsi), %r9         /* Load element */
    add     %rax, %r9           /* Add running sum */
    mov     %r9, (%rdx)         /* Store result */
    mov     %r9, %rax           /* Update running sum */
    add     $8, %rsi
    add     $8, %rdx
    dec     %r8
    jnz     .Ltail_iter

.Ldone:
    vzeroupper                  /* Clean upper YMM state for ABI compatibility */
    ret

.size prefix_sum, .-prefix_sum
