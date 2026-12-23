/* double nrm2(long n, const double *x)
 *
 *   rdi = n  (n >= 1)
 *   rsi = x  (array of n doubles)
 *   returns sqrt(sum_i x[i]^2) in xmm0
 *
 * System V AMD64 calling convention, no external calls.
 * Uses AVX for the main loop (4 doubles per iteration),
 * scalar SSE2-style tail, sqrtsd for the final square root.
 */
    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    vxorpd  %ymm0, %ymm0, %ymm0         /* ymm0: 4 partial sums          */
    vxorpd  %xmm1, %xmm1, %xmm1         /* xmm1: scalar (tail) sum       */
    movq    %rdi, %rcx
    andq    $-4, %rcx                   /* rcx = n rounded down to mult. of 4 */
    xorq    %rax, %rax                  /* rax = i = 0                   */

    /* ---------- main vector loop: 4 doubles per iteration ---------- */
.Lloop4:
    cmpq    %rcx, %rax
    jge     .Lreduce
    vmovupd (%rsi,%rax,8), %ymm2        /* load x[i..i+3]                */
    vmulpd  %ymm2, %ymm2, %ymm2         /* square each lane              */
    vaddpd  %ymm2, %ymm0, %ymm0         /* accumulate                    */
    addq    $4, %rax
    jmp     .Lloop4

    /* ---------- horizontal reduction of ymm0 into xmm1 ---------- */
.Lreduce:
    vextractf128 $1, %ymm0, %xmm2       /* xmm2 = high 128 bits          */
    vaddpd  %xmm2, %xmm0, %xmm0         /* fold high into low            */
    vunpckhpd %xmm0, %xmm0, %xmm2       /* xmm2[0] = xmm0[1]             */
    vaddsd  %xmm2, %xmm0, %xmm0         /* final vector partial sum      */
    vaddsd  %xmm0, %xmm1, %xmm1         /* merge into total              */

    /* ---------- tail loop: remaining n % 4 elements ---------- */
.Ltail:
    cmpq    %rdi, %rax
    jge     .Ldone
    vmovsd  (%rsi,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %rax
    jmp     .Ltail

.Ldone:
    vsqrtsd %xmm1, %xmm1, %xmm0         /* return sqrt(s)                */
    vzeroupper                          /* avoid SSE/AVX transition cost */
    ret
    .size   nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
