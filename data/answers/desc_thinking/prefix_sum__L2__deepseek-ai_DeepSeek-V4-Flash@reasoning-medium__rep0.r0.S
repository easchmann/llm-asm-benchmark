/* prefix_sum: out[i] = sum_{j=0..i} a[j] */
.globl prefix_sum
.text
prefix_sum:
    /* rdi = n, rsi = a, rdx = out */
    test %rdi, %rdi
    jz  .Ldone          /* n == 0 (should not happen) */

    cmpq $1, %rdi
    jne .Lgeneral       /* if n != 1 */

    /* handle n == 1 */
    movq (%rsi), %rax
    movq %rax, (%rdx)
    ret

.Lgeneral:
    xorl %r8d, %r8d     /* running sum = 0 */
    xorl %ecx, %ecx     /* index i = 0 */
    leaq -1(%rdi), %r9  /* r9 = n-1 */

.Lloop:
    cmpq %r9, %rcx
    jge .Lremainder     /* if i >= n-1, exit main loop */

    /* load two 64-bit elements a[i], a[i+1] */
    movdqu (%rsi,%rcx,8), %xmm0

    /* local prefix sum within the pair:
       xmm0 = [a_i, a_i + a_{i+1}] */
    movdqa %xmm0, %xmm1
    psrldq $8, %xmm1    /* [0, a_i] */
    paddq  %xmm1, %xmm0

    /* add running sum to both elements */
    movq %r8, %xmm2
    punpcklqdq %xmm2, %xmm2  /* [run, run] */
    paddq %xmm2, %xmm0

    /* store result */
    movdqu %xmm0, (%rdx,%rcx,8)

    /* update running sum: run = run + a_i + a_{i+1} = element 1 of xmm0 */
    pextrq $1, %xmm0, %r8

    addq $2, %rcx       /* i += 2 */
    jmp .Lloop

.Lremainder:
    cmpq %rdi, %rcx
    jge .Ldone          /* if i >= n, done */

    /* process remaining single element */
    movq (%rsi,%rcx,8), %rax
    addq %r8, %rax
    movq %rax, (%rdx,%rcx,8)

.Ldone:
    ret
