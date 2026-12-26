.text
.globl syrk
.type syrk, @function

/*
   void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
   n = rdi, m = rsi, alpha = xmm0, beta = xmm1, C = rdx, A = rcx
   Only updates lower triangle of C (j <= i)
*/

syrk:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    movq %rdi, %r12          /* r12 = n */
    movq %rsi, %r13          /* r13 = m */
    movq %rdx, %r14          /* r14 = C */
    movq %rcx, %r15          /* r15 = A */

    /* Broadcast alpha and beta */
    vbroadcastsd %xmm0, %ymm8   /* ymm8 = alpha */
    vbroadcastsd %xmm1, %ymm9   /* ymm9 = beta */

    xorq %rbx, %rbx          /* i = 0 */

.Louter_i:
    cmpq %r12, %rbx
    jge .Ldone

    /* r9 = i */
    movq %rbx, %r9

    /* Compute &C[i][0] = C + i*n */
    movq %r14, %rax
    imulq %r12, %rbx
    addq %rbx, %rax          /* rax = &C[i][0] */
    movq %r9, %rbx           /* restore i in rbx */

    xorq %r8, %r8            /* j = 0 */

.Linner_j:
    cmpq %r9, %r8
    jg .Lnext_i

    /* Compute pA_i = A + i*m */
    movq %r15, %rcx
    imulq %r13, %r9
    addq %rcx, %r9           /* r9 = pA_i */

    /* Compute pA_j = A + j*m */
    movq %r15, %rdx
    imulq %r13, %r8
    addq %rdx, %r8           /* r8 = pA_j */

    /* Dot product loop over k = 0..m-1 (vector + tail) */
    xorq %r10, %r10          /* k = 0 */
    vxorpd %ymm10, %ymm10, %ymm10   /* sum = 0 (4 doubles) */
    movq %r13, %r11

.Lvec_loop:
    cmpq $4, %r11
    jl .Lscalar_tail
    vmovupd (%r9,%r10,8), %ymm11
    vmovupd (%r8,%r10,8), %ymm12
    vmulpd %ymm12, %ymm11, %ymm13
    vaddpd %ymm13, %ymm10, %ymm10
    addq $4, %r10
    subq $4, %r11
    jmp .Lvec_loop

.Lscalar_tail:
    vxorpd %xmm14, %xmm14, %xmm14
.Lscalar_loop:
    cmpq $0, %r11
    jle .Lend_dot
    vmovsd (%r9,%r10,8), %xmm15
    vmulsd (%r8,%r10,8), %xmm15, %xmm15
    vaddsd %xmm15, %xmm14, %xmm14
    incq %r10
    decq %r11
    jmp .Lscalar_loop

.Lend_dot:
    /* Horizontal sum of ymm10: extract 128-bit halves and add */
    vextractf128 $1, %ymm10, %xmm16    /* SSE2 OK, this works with AVX2 */
    vaddpd %xmm16, %xmm10, %xmm17
    vhaddpd %xmm17, %xmm17, %xmm17     /* this also works with AVX2 */
    vaddsd %xmm14, %xmm17, %xmm17   /* add scalar tail */

    /* C[i][j] = alpha * dot + beta * C[i][j] */
    movq %r14, %rcx
    imulq %r12, %r9
    addq %rcx, %r9           /* r9 = &C[i][0] */
    vmovsd (%r9,%r8,8), %xmm18
    vmulsd %xmm9, %xmm18, %xmm18
    vmulsd %xmm8, %xmm17, %xmm17
    vaddsd %xmm18, %xmm17, %xmm17
    vmovsd %xmm17, (%r9,%r8,8)

    /* Restore i for next iteration */
    movq %rbx, %r9

    incq %r8
    jmp .Linner_j

.Lnext_i:
    incq %rbx
    jmp .Louter_i

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size syrk, .-syrk
