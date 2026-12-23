/*
 * void bicg(long m, long n, const double *A,
 *           double *s, double *q, const double *p, const double *r);
 *
 * A : n x m, row-major, element (i,j) is A[i*m + j]
 * s, p : m elements      q, r : n elements
 *
 *   s[:] = 0
 *   for i = 0 .. n-1:
 *       q[i] = sum_j A[i][j] * p[j]
 *       for j = 0 .. m-1:  s[j] += r[i] * A[i][j]
 *
 * GNU as, AT&T syntax, x86-64 System V ABI, SSE2/AVX/AVX2 only.
 */

        .text
        .p2align 4
        .globl  bicg
        .type   bicg, @function
bicg:
        pushq   %rbx
        pushq   %r12

        movq    %rcx, %rbx              /* rbx = s base (constant)   */
        movq    %r9, %r12               /* r12 = p base (constant)   */
        movq    %rdi, %r10              /* r10 = m (constant)        */
        movq    %rsi, %rdi              /* rdi = n (row counter)     */
        movq    24(%rsp), %r11          /* r11 = r base (advancing)  */

        vxorpd  %ymm8, %ymm8, %ymm8     /* zero vector               */

        /* ------------------ s[:] = 0 ------------------ */
        movq    %rbx, %rsi              /* store pointer             */
        movq    %r10, %rax              /* element counter           */
        cmpq    $4, %rax
        jb      .Lz_tail
.Lz4:
        vmovupd %ymm8, (%rsi)           /* zero 4 doubles            */
        addq    $32, %rsi
        subq    $4, %rax
        cmpq    $4, %rax
        jae     .Lz4
.Lz_tail:
        testq   %rax, %rax
        jz      .Lz_done
.Lz1:
        vmovsd  %xmm8, (%rsi)           /* scalar tail (<= 3 if any) */
        addq    $8, %rsi
        decq    %rax
        jnz     .Lz1
.Lz_done:

        testq   %rdi, %rdi              /* guard against n == 0      */
        jz      .Ldone

        /* ------------------ row loop ------------------ */
.Lrow:
        movq    %rbx, %rcx              /* s pointer for this row    */
        movq    %r12, %rsi              /* p pointer for this row    */

        vmovsd  (%r11), %xmm4           /* r[i]                      */
        vbroadcastsd %xmm4, %ymm3       /* ymm3 = r[i] x 4           */

        vxorpd  %ymm0, %ymm0, %ymm0     /* dot accumulators (2 chains)*/
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm7, %ymm7, %ymm7     /* scalar dot accumulator    */

        movq    %r10, %rax              /* remaining columns         */
        cmpq    $8, %rax
        jb      .Lv4

        /* 8 columns per iteration, 2 independent accumulator chains */
.Lv8:
        vmovupd (%rdx), %ymm2                   /* A[i][j..j+3]      */
        vmulpd  (%rsi), %ymm2, %ymm5            /* * p[j..]          */
        vaddpd  %ymm5, %ymm0, %ymm0             /* dot acc           */
        vmulpd  %ymm3, %ymm2, %ymm5             /* r[i] * A          */
        vaddpd  (%rcx), %ymm5, %ymm5            /* + s[j..]          */
        vmovupd %ymm5, (%rcx)

        vmovupd 32(%rdx), %ymm2
        vmulpd  32(%rsi), %ymm2, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1
        vmulpd  %ymm3, %ymm2, %ymm6
        vaddpd  32(%rcx), %ymm6, %ymm6
        vmovupd %ymm6, 32(%rcx)

        addq    $64, %rdx
        addq    $64, %rsi
        addq    $64, %rcx
        subq    $8, %rax
        cmpq    $8, %rax
        jae     .Lv8

.Lv4:
        cmpq    $4, %rax
        jb      .Lsc
        vmovupd (%rdx), %ymm2                   /* one 4-wide chunk  */
        vmulpd  (%rsi), %ymm2, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmulpd  %ymm3, %ymm2, %ymm5
        vaddpd  (%rcx), %ymm5, %ymm5
        vmovupd %ymm5, (%rcx)
        addq    $32, %rdx
        addq    $32, %rsi
        addq    $32, %rcx
        subq    $4, %rax

        /* scalar tail: at most 3 elements */
.Lsc:
        testq   %rax, %rax
        jz      .Lsum
.Lsc1:
        vmovsd  (%rdx), %xmm2                   /* A[i][j]           */
        vmulsd  (%rsi), %xmm2, %xmm5            /* * p[j]            */
        vaddsd  %xmm5, %xmm7, %xmm7             /* scalar dot acc    */
        vmulsd  %xmm4, %xmm2, %xmm5             /* r[i] * A[i][j]    */
        vaddsd  (%rcx), %xmm5, %xmm5            /* + s[j]            */
        vmovsd  %xmm5, (%rcx)
        addq    $8, %rdx
        addq    $8, %rsi
        addq    $8, %rcx
        decq    %rax
        jnz     .Lsc1

        /* --------- horizontal sum -> q[i] --------- */
.Lsum:
        vaddpd  %ymm1, %ymm0, %ymm0             /* combine chains    */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vshufpd $1, %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm7, %xmm0, %xmm0             /* + scalar part     */
        vmovsd  %xmm0, (%r8)                    /* q[i] = ...        */

        addq    $8, %r8                         /* next q element    */
        addq    $8, %r11                        /* next r element    */
                                                 /* rdx already points
                                                    at row i+1        */
        decq    %rdi
        jnz     .Lrow

.Ldone:
        vzeroupper
        popq    %r12
        popq    %rbx
        ret

        .size   bicg, .-bicg

        .section        .note.GNU-stack,"",@progbits
