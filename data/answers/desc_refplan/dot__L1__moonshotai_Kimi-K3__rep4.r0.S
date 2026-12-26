    .text
    .globl dot
    .type dot, @function

/* double dot(long n, const double *x, const double *y)
   rdi = n, rsi = x, rdx = y, result returned in xmm0 */
dot:
    vxorpd %ymm0, %ymm0, %ymm0      /* ymm0 = four partial sums, all 0.0 */
    movq %rdi, %rax
    andq $-4, %rax                  /* rax = n & -4 (vector loop bound) */
    xorl %ecx, %ecx                 /* i = 0 */

    /* vector loop: process 4 doubles per iteration */
.Lvec_loop:
    cmpq %rax, %rcx
    jge .Lreduce
    vmovupd (%rsi,%rcx,8), %ymm1    /* ymm1 = x[i..i+3] */
    vmulpd (%rdx,%rcx,8), %ymm1, %ymm1  /* ymm1 = x[i..i+3] * y[i..i+3] */
    vaddpd %ymm1, %ymm0, %ymm0      /* accumulate */
    addq $4, %rcx
    jmp .Lvec_loop

    /* reduce ymm0 to a scalar in the low lane of xmm0 */
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1   /* xmm1 = high 128 bits */
    vaddpd %xmm1, %xmm0, %xmm0      /* xmm0 = (lane0+lane2, lane1+lane3) */
    vhaddpd %xmm0, %xmm0, %xmm0     /* low lane = total of the 4 partial sums */
                                    /* (zero accumulator => 0.0 when n < 4) */

    /* scalar loop: remaining n mod 4 elements (or all of them if n < 4) */
.Lscalar_loop:
    cmpq %rdi, %rcx
    jge .Ldone
    vmovsd (%rsi,%rcx,8), %xmm1     /* xmm1 = x[i] */
    vmulsd (%rdx,%rcx,8), %xmm1, %xmm1  /* xmm1 = x[i] * y[i] */
    vaddsd %xmm1, %xmm0, %xmm0      /* accumulate into low lane */
    addq $1, %rcx
    jmp .Lscalar_loop

.Ldone:
    vzeroupper                      /* leaves xmm0 (the result) intact */
    ret
    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
