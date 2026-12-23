/* scal: multiply each element of x by a */
    .text
    .globl scal
    .type scal, @function
scal:
    /* n -> rdi, x -> rsi, a -> xmm0 */
    testq   %rdi, %rdi
    jle     .Ldone          /* if n <= 0, nothing to do */

    /* Broadcast a into all four lanes of ymm0 */
    vbroadcastsd %xmm0, %ymm0

    /* Compute end of vector part: rax = n & -4 */
    movq    %rdi, %rcx
    andq    $-4, %rcx       /* rcx = n & ~3 */
    xorl    %eax, %eax      /* i = 0 */

.Lvector_loop:
    cmpq    %rcx, %rax
    jge     .Lscalar_loop   /* if i >= vec_end, done with vector part */
    vmovupd (%rsi,%rax,8), %ymm1   /* load 4 doubles */
    vmulpd  %ymm0, %ymm1, %ymm1    /* multiply by a */
    vmovupd %ymm1, (%rsi,%rax,8)   /* store back */
    addq    $4, %rax
    jmp     .Lvector_loop

.Lscalar_loop:
    cmpq    %rdi, %rax
    jge     .Lfinish        /* if i >= n, done */
    vmulsd  (%rsi,%rax,8), %xmm0, %xmm1  /* one double */
    vmovsd  %xmm1, (%rsi,%rax,8)
    incq    %rax
    jmp     .Lscalar_loop

.Lfinish:
    vzeroupper
.Ldone:
    ret
    .size scal, .-scal
