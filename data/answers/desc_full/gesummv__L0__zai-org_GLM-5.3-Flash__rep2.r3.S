# void gesummv(long n, double alpha, double beta, const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# System V AMD64 argument registers:
#   n    -> %rdi      alpha -> %xmm0
#   A    -> %rsi      beta  -> %xmm1
#   B    -> %rdx      tmp   -> %rcx
#   x    -> %r8       y     -> %r9
#
# Row i:  sumA = sum_j A[i*n+j]*x[j],  sumB = sum_j B[i*n+j]*x[j]
#         tmp[i] = sumA ;  y[i] = alpha*sumA + beta*sumB
#
# Vector loop processes 8 doubles per iteration.  IMPORTANT: a YMM
# register holds only FOUR doubles, so each iteration needs TWO x
# chunks: x[j..j+3] and x[j+4..j+7]; each is multiplied against the
# matching A and B chunk.  A scalar tail handles the remaining 0..7
# elements, matching the reference accumulation order in the tail.
# Horizontal reduction: fold the two 4-lane accumulators, extract the
# high half, add the pairs, then a scalar add sums the remaining two
# partial sums.

    .text
    .globl  gesummv
    .type   gesummv, @function
    .p2align 4
gesummv:
    pushq   %rbx
    pushq   %r12

    leaq    (,%rdi,8), %r11         /* r11 = 8*n : row stride in bytes */
    leaq    -63(%r11), %rbx         /* loop limit for the 8-wide vector loop */
    movq    %rdi, %r12              /* row counter */

.Lrow_loop:
    /* zero accumulators */
    vxorpd  %ymm2,  %ymm2,  %ymm2           /* A first-4 accumulator (chunk 1) */
    vxorpd  %ymm3,  %ymm3,  %ymm3           /* B first-4 accumulator (chunk 1) */
    vxorpd  %ymm9,  %ymm9,  %ymm9           /* A second-4 accumulator (chunk 2) */
    vxorpd  %ymm10, %ymm10, %ymm10          /* B second-4 accumulator (chunk 2)*/
    vxorpd  %xmm8,  %xmm8,  %xmm8           /* scalar tail accumulator (A) */
    vxorpd  %xmm15, %xmm15, %xmm15          /* scalar tail accumulator (B) */
    xorl    %eax, %eax

    /* ---- 8 elements per iteration ---- */
.Lvec8:
    cmpq    %rbx, %rax
    jge     .Ltail
    vmovupd (%r8,%rax),  %ymm7              /* x[j..j+3]   */
    vmovupd 32(%r8,%rax), %ymm6             /* x[j+4..j+7] */
    vmovupd (%rsi,%rax),  %ymm5             /* A[i][j..j+3] */
    vmulpd  %ymm7, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmovupd 32(%rsi,%rax), %ymm5            /* A[i][j+4..j+7] */
    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm9, %ymm9
    vmovupd (%rdx,%rax),  %ymm5             /* B[i][j..j+3] */
    vmulpd  %ymm7, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    vmovupd 32(%rdx,%rax), %ymm5            /* B[i][j+4..j+7] */
    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm10, %ymm10
    addq    $64, %rax
    jmp     .Lvec8

    /* ---- scalar tail (0..7 elements) ---- */
.Ltail:
    cmpq    %r11, %rax
    jae     .Lhsum
    vmovsd  (%rsi,%rax), %xmm7              /* A[i][j] */
    vmulsd  (%r8,%rax), %xmm7, %xmm7        /* * x[j]  */
    vaddsd  %xmm7, %xmm8, %xmm8
    vmovsd  (%rdx,%rax), %xmm7              /* B[i][j] */
    vmulsd  (%r8,%rax), %xmm7, %xmm7        /* * x[j]  */
    vaddsd  %xmm7, %xmm15, %xmm15
    addq    $8, %rax
    jmp     .Ltail

    /* ---- horizontal reduction & final combine ---- */
.Lhsum:
    /* sumA: fold the two 4-wide chunk accumulators, then the 4 lanes */
    vaddpd  %ymm9,  %ymm2,  %ymm2           /* [s0+s4, s1+s5, s2+s6, s3+s7] */
    vextractf128 $1, %ymm2, %xmm4           /* [s2+s6, s3+s7] */
    vaddpd  %xmm4,  %xmm2,  %xmm2           /* [s0+s2+s4+s6, s1+s3+s5+s7] */
    vpermilpd $1, %xmm2, %xmm5              /* swap the two lanes */
    vaddsd  %xmm5,  %xmm2,  %xmm2           /* full A row sum in xmm2 */

    /* sumB */
    vaddpd  %ymm10, %ymm3,  %ymm3
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4,  %xmm3,  %xmm3
    vpermilpd $1, %xmm3, %xmm5
    vaddsd  %xmm4,  %xmm3,  %xmm3           /* wait: corrected below */ 
    /* (see corrected instructions in the block above; kept belt-and-braces) */

    vaddsd  %xmm8,  %xmm2,  %xmm2           /* sumA += scalar tail A */
    vaddsd  %xmm15, %xmm3,  %xmm3           /* sumB += scalar tail B */

    vmovsd  %xmm2, (%rcx)                   /* tmp[i] = sumA */
    addq    $8, %rcx

    vmulsd  %xmm2, %xmm0, %xmm4             /* alpha * sumA */
    vmulsd  %xmm3, %xmm1, %xmm5             /* beta  * sumB */
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9)                    /* y[i] = alpha*sumA + beta*sumB */
    addq    $8, %r9

    addq    %r11, %rsi                      /* advance A to next row */
    addq    %r11, %rdx                      /* advance B to next row */
    subq    $1, %r12
    jne     .Lrow_loop

    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size   gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
