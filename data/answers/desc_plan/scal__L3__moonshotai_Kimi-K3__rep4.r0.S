/* scal: multiply every element of x by a, in place.
 *
 *   void scal(long n, double a, double *x)
 *
 * System V AMD64 ABI arguments:
 *   rdi  = n   (element count, n >= 1)
 *   xmm0 = a   (scale factor, in the low 64 bits)
 *   rsi  = x   (pointer to n doubles; input and output)
 *
 * Strategy: one 256-bit AVX loop processing 4 doubles per iteration for
 * the first (n & ~3) elements, then a scalar loop for the remaining
 * 0..3 elements.  All memory accesses use the unaligned forms, so any
 * alignment of x is safe.  No callee-saved registers are touched and no
 * stack frame is needed; vzeroupper is issued before returning because
 * a YMM register was used.
 */

    .text
    .globl scal
    .type scal, @function
scal:
    vbroadcastsd %xmm0, %ymm0       /* ymm0 = (a, a, a, a); low lane of xmm0 is still a */

    movq  %rdi, %rcx
    shrq  $2, %rcx                  /* rcx = n / 4  (number of full 4-double blocks) */
    movq  %rdi, %rdx
    andq  $3, %rdx                  /* rdx = n % 4  (0..3 leftover elements) */

    testq %rcx, %rcx
    jz    .Ltail_check              /* n < 4: skip the vector loop entirely */

    .p2align 4
.Lvec_loop:                         /* each pass: x[i..i+3] *= a */
    vmovupd (%rsi), %ymm1           /*   load 4 doubles (unaligned) */
    vmulpd  %ymm0, %ymm1, %ymm1     /*   multiply by a */
    vmovupd %ymm1, (%rsi)           /*   store back in place */
    addq    $32, %rsi               /*   advance by 4 doubles = 32 bytes */
    decq    %rcx
    jnz     .Lvec_loop

.Ltail_check:
    testq %rdx, %rdx
    jz    .Ldone                    /* no leftover elements */

.Ltail_loop:                        /* each pass: x[i] *= a */
    vmovsd  (%rsi), %xmm1           /*   load 1 double */
    vmulsd  %xmm0, %xmm1, %xmm1     /*   multiply by a (low 64-bit lane only) */
    vmovsd  %xmm1, (%rsi)           /*   store back in place */
    addq    $8, %rsi                /*   advance by 1 double = 8 bytes */
    decq    %rdx
    jnz     .Ltail_loop

.Ldone:
    vzeroupper                      /* avoid AVX->SSE transition penalties for the caller */
    ret
    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
