/* lower_bound function in x86-64 AT&T syntax */
    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    /* Arguments:
       rdi = n
       rsi = sorted
       rdx = q
       rcx = keys
       r8  = idx
    */

    /* move some arguments to callee-saved-able registers */
    movq %rdi, %r11            /* r11 = n */
    movq %rdx, %r10            /* r10 = q */

    /* compute maximum iterations: ceil(log2(n)) = bsr(n)+1 */
    bsrq %r11, %rax            /* index of highest set bit of n */
    incq %rax
    movq %rax, %r9             /* r9 = max_iter */

    /* if q >= 4, vectorised path */
    cmpq $4, %r10
    jl  .L_remainder

    /* precompute constants for vector loop */
    vpcmpeqd %ymm8, %ymm8, %ymm8   /* ymm8 = all ones (for complement) */
    movl $1, %eax
    vpbroadcastq %rax, %ymm6       /* ymm6 = 1 */

.L_chunk_loop:
    /* load 4 keys */
    vmovdqu (%rcx), %ymm2

    /* lo = 0, hi = n */
    vpxor %ymm0, %ymm0, %ymm0
    vpbroadcastq %r11, %ymm1

    /* iteration counter */
    movq %r9, %rax

.L_iter_loop:
    /* active = (hi > lo) */
    vpcmpgtq %ymm0, %ymm1, %ymm7
    vptest %ymm7, %ymm7
    jz   .L_iter_done

    /* mid = lo + (hi - lo) / 2 */
    vpsubq %ymm0, %ymm1, %ymm3
    vpsrlq $1, %ymm3, %ymm3
    vpaddq %ymm0, %ymm3, %ymm3

    /* gather sorted[mid] for active lanes */
    vmovdqa %ymm7, %ymm4            /* mask = active */
    vpgatherqq (%rsi,%ymm3,8), %ymm4, %ymm5  /* ymm5 = sorted[mid] (only active) */

    /* cond = (key > sorted[mid]) */
    vpcmpgtq %ymm5, %ymm2, %ymm4

    /* lo_update_mask = active & cond */
    vpand %ymm4, %ymm7, %ymm9
    /* hi_update_mask = active & ~cond */
    vpxor %ymm4, %ymm8, %ymm10
    vpand %ymm10, %ymm7, %ymm10

    /* mid + 1 */
    vpaddq %ymm6, %ymm3, %ymm11

    /* update lo and hi */
    vblendvpd %ymm9, %ymm11, %ymm0, %ymm0   /* lo = mask_lo ? mid+1 : lo */
    vblendvpd %ymm10, %ymm3, %ymm1, %ymm1   /* hi = mask_hi ? mid : hi */

    decq %rax
    jnz  .L_iter_loop

.L_iter_done:
    vmovdqu %ymm0, (%r8)         /* store lower bound for 4 keys */

    /* advance pointers */
    addq $32, %rcx
    addq $32, %r8
    subq $4, %r10
    cmpq $4, %r10
    jge  .L_chunk_loop

.L_remainder:
    testq %r10, %r10
    jz   .L_done

.L_rem_loop:
    /* scalar processing for remaining 1-3 keys */
    movq (%rcx), %rdx            /* key */
    xorl %eax, %eax              /* lo = 0 */
    movq %r11, %r9               /* hi = n */

.L_rem_while:
    cmpq %r9, %rax
    jge  .L_rem_store

    /* mid = lo + (hi - lo) / 2 */
    movq %r9, %rdi
    subq %rax, %rdi
    shrq %rdi
    addq %rax, %rdi

    movq (%rsi,%rdi,8), %r11     /* load sorted[mid] */
    cmpq %rdx, %r11
    jge  .L_rem_else             /* if sorted[mid] >= key, hi = mid */

    /* else lo = mid + 1 */
    leaq 1(%rdi), %rax
    jmp  .L_rem_while

.L_rem_else:
    movq %rdi, %r9               /* hi = mid */
    jmp  .L_rem_while

.L_rem_store:
    movq %rax, (%r8)             /* idx[0] = lo */
    addq $8, %rcx
    addq $8, %r8
    decq %r10
    jnz  .L_rem_loop

.L_done:
    vzeroupper
    ret
.size lower_bound, .-lower_bound
