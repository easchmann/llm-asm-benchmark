/* lower_bound.S - AVX2 vectorized lower_bound for multiple keys */
#include <asm/asm.h>

.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to preserved registers */
    movq    %rdi, %r12          /* n */
    movq    %rsi, %r13          /* sorted */
    movq    %rdx, %rbx          /* q */
    movq    %rcx, %r14          /* keys */
    movq    %r8,  %r15          /* idx */

    /* Compute number of full 4-key chunks */
    movq    %rbx, %rax
    shrq    $2, %rax            /* q4 = q / 4 */
    testq   %rax, %rax
    jz      scalar_loop         /* No full chunks, go to scalar */

    /* Prepare constant vectors */
    vpcmpeqq %ymm8, %ymm8, %ymm8       /* ymm8 = all ones (mask) */
    vmovq    $1, %xmm9
    vpbroadcastq %xmm9, %ymm9          /* ymm9 = 1 */
    vmovq    %r12, %xmm10
    vpbroadcastq %xmm10, %ymm10        /* ymm10 = n (broadcast) */

    /* Vector loop: process 4 keys per iteration */
vector_loop:
    /* Load 4 keys */
    vmovdqu (%r14), %ymm0

    /* Initialize low = 0, high = n */
    vpxor   %ymm1, %ymm1, %ymm1        /* low = 0 */
    vmovdqa %ymm10, %ymm2              /* high = n */

search_loop:
    /* mid = (low + high) >> 1 */
    vmovdqa %ymm1, %ymm3               /* mid = low */
    vpaddq  %ymm2, %ymm3, %ymm3        /* mid = low + high */
    vpsrlq  $1, %ymm3, %ymm3           /* mid = (low+high)/2 */

    /* mid_plus1 = mid + 1 */
    vmovdqa %ymm3, %ymm4
    vpaddq  %ymm9, %ymm4, %ymm4        /* mid+1 */

    /* Gather sorted[mid] for each lane */
    vpgatherqq (%r13, %ymm3, 8), %ymm8, %ymm5   /* ymm5 = sorted[mid] */

    /* mask_lt = (keys > sorted[mid]) */
    vpcmpgtq %ymm5, %ymm0, %ymm6       /* ymm6 = (keys > sorted[mid]) */

    /* mask_ge = ~mask_lt */
    vpandn  %ymm6, %ymm8, %ymm7        /* ymm7 = ~ymm6 & all_ones */

    /* Update high = (high & mask_lt) | (mid & mask_ge) */
    vpand   %ymm6, %ymm2, %ymm11       /* tmp = high & mask_lt */
    vpand   %ymm7, %ymm3, %ymm2        /* tmp2 = mid & mask_ge */
    vpor    %ymm11, %ymm2, %ymm2       /* high = tmp | tmp2 */

    /* Update low = (low & mask_ge) | (mid_plus1 & mask_lt) */
    vpand   %ymm7, %ymm1, %ymm11       /* tmp = low & mask_ge */
    vpand   %ymm6, %ymm4, %ymm1        /* tmp2 = mid_plus1 & mask_lt */
    vpor    %ymm11, %ymm1, %ymm1       /* low = tmp | tmp2 */

    /* Check if any low < high (i.e., high > low) */
    vpcmpgtq %ymm1, %ymm2, %ymm11      /* ymm11 = (high > low) */
    vptest  %ymm11, %ymm11
    jnz     search_loop

    /* Store 4 results */
    vmovdqu %ymm1, (%r15)

    /* Advance pointers and loop */
    addq    $32, %r14                  /* keys += 4*8 */
    addq    $32, %r15                  /* idx  += 4*8 */
    decq    %rax
    jnz     vector_loop

scalar_loop:
    /* Handle remaining 0-3 keys */
    andq    $3, %rbx                   /* rem = q % 4 */
    jz      done

scalar_loop_label:
    /* Load key */
    movq    (%r14), %rdi
    addq    $8, %r14

    /* Scalar binary search */
    xorq    %rcx, %rcx                 /* low = 0 */
    movq    %r12, %r8                  /* high = n */

scalar_search:
    cmpq    %rcx, %r8
    jle     scalar_store               /* if low >= high, done */
    movq    %rcx, %r9
    addq    %r8, %r9
    shrq    $1, %r9                    /* mid = (low+high)/2 */
    movq    (%r13, %r9, 8), %r10       /* sorted[mid] */
    cmpq    %rdi, %r10
    jge     scalar_high                /* if sorted[mid] >= key */
    leaq    1(%r9), %rcx               /* low = mid + 1 */
    jmp     scalar_search

scalar_high:
    movq    %r9, %r8                   /* high = mid */
    jmp     scalar_search

scalar_store:
    movq    %rcx, (%r15)               /* store lower bound */
    addq    $8, %r15
    decq    %rbx
    jnz     scalar_loop_label

done:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size lower_bound, .-lower_bound
