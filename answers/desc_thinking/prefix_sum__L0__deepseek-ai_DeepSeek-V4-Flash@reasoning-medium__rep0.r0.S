/* prefix_sum: computes prefix sums of an array of longs.
   void prefix_sum(long n, const long *a, long *out)
   Uses AVX2 to process 4 elements per iteration.
*/
    .text
    .globl  prefix_sum
    .type   prefix_sum, @function

prefix_sum:
    /* rax will hold the running sum (carry) */
    xorl    %eax, %eax

    /* If n < 4, process all elements scalar */
    cmpq    $4, %rdi
    jl      .Ltail_setup

    /* Number of full 4-element blocks: r8 = n / 4 */
    movq    %rdi, %r8
    shrq    $2, %r8

    /* i = 0 */
    xorl    %ecx, %ecx

.Lloop4:
    /* Load 4 longs: a[i], a[i+1], a[i+2], a[i+3] */
    vmovdqu (%rsi,%rcx,8), %ymm0

    /* Local prefix sums inside each 128-bit lane:
       ymm0 = [a, a+b, c, c+d] */
    vpslldq $8, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0

    /* Extract sum of the low lane (a+b) and add it to the high lane */
    vextracti128 $0, %ymm0, %xmm2
    vpextrq $1, %xmm2, %r9       /* r9 = a+b */
    vmovq   %r9, %xmm2
    vpbroadcastq %xmm2, %xmm2    /* [a+b, a+b] */
    vpxor   %ymm3, %ymm3, %ymm3
    vinserti128 $1, %xmm2, %ymm3, %ymm3   /* [0,0,a+b,a+b] */
    vpaddq  %ymm3, %ymm0, %ymm0  /* [a, a+b, a+b+c, a+b+c+d] */

    /* Add the scalar carry (running sum) to all elements */
    movq    %rax, %xmm2
    vpbroadcastq %xmm2, %ymm2
    vpaddq  %ymm2, %ymm0, %ymm0

    /* Store the block */
    vmovdqu %ymm0, (%rdx,%rcx,8)

    /* Update carry with the last element of the block */
    vextracti128 $1, %ymm0, %xmm3
    vpextrq $1, %xmm3, %rax

    /* Advance by 4 */
    addq    $4, %rcx
    decq    %r8
    jnz     .Lloop4

    /* Remaining elements (0..3) */
    movq    %rdi, %r9
    subq    %rcx, %r9
    jmp     .Ltail

.Ltail_setup:
    /* For n < 4, start from i = 0 and process all n elements */
    xorl    %ecx, %ecx
    movq    %rdi, %r9

.Ltail:
    /* Scalar loop for leftover elements */
    testq   %r9, %r9
    jle     .Ldone
    movq    (%rsi,%rcx,8), %r10
    addq    %r10, %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    decq    %r9
    jmp     .Ltail

.Ldone:
    vzeroupper          /* Clear upper YMM bits before returning */
    ret

    .size   prefix_sum, .-prefix_sum
