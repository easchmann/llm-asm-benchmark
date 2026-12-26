/* prefix_sum: computes cumulative sum of array a into out */
    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    /* rdi = n, rsi = a, rdx = out */
    xorq %rcx, %rcx          /* i = 0 */
    xorq %r8, %r8            /* sum = 0 */

    /* if n < 2, skip vector loop */
    cmpq $2, %rdi
    jl  .Ltail

.Lvec_loop:
    /* while i+2 <= n */
    leaq 2(%rcx), %rax
    cmpq %rax, %rdi
    jl  .Ltail

    /* load a[i], a[i+1] */
    movdqu (%rsi,%rcx,8), %xmm0

    /* prefix sum inside 2-lane vector:
       [a0, a1] -> [a0, a0+a1] */
    movdqa %xmm0, %xmm1
    psrlq $64, %xmm1         /* [0, a0] */
    paddq %xmm1, %xmm0       /* [a0, a0+a1] */

    /* extract block sum (a0+a1) for running sum update */
    movhlps %xmm0, %xmm1     /* low64(xmm1) = high64(xmm0) = a0+a1 */
    movq %xmm1, %rax

    /* add old running sum to both lanes */
    movq %r8, %xmm2          /* [sum, 0] */
    punpcklqdq %xmm2, %xmm2  /* [sum, sum] */
    paddq %xmm2, %xmm0       /* [sum+a0, sum+a0+a1] */

    /* store out[i], out[i+1] */
    movdqu %xmm0, (%rdx,%rcx,8)

    /* update running sum */
    addq %rax, %r8

    addq $2, %rcx
    jmp .Lvec_loop

.Ltail:
    /* scalar remainder */
    cmpq %rdi, %rcx
    jge .Ldone
    movq (%rsi,%rcx,8), %rax
    addq %rax, %r8
    movq %r8, (%rdx,%rcx,8)
    incq %rcx
    jmp .Ltail

.Ldone:
    ret
.size prefix_sum, .-prefix_sum
