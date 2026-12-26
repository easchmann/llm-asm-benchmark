/*
 * void cross_accumulate(const double *b, double *v, long n,
 *                       const double *K, double *u, const double *c);
 *
 *   u += K b       u[i] += sum_j K[j*n + i] * b[j]
 *   v += K^T c     v[j] += sum_i K[j*n + i] * c[i]
 *
 * K is n x n, column major: element (i,j) is K[j*n + i], so column j is the
 * contiguous run K[j*n ... j*n + n - 1].  u, v are accumulated into their
 * initial contents.  System V AMD64 ABI, GNU assembler, AT&T syntax.
 *
 * Strategy: walk over the columns of K once.  For column j
 *   - the whole column is used to update u  (u += col_j * b[j])
 *   - the same column is dotted with c      (v[j] += col_j . c)
 * Both are done in a single pass over the column (8 doubles per iteration).
 * ymm0  = b[j] broadcast
 * ymm15/ymm14 = dot product partial sums (4 lanes each)
 * ymm7  = scalar tail part of the dot product (lane 0)
 */

        .text
        .globl  cross_accumulate
        .type   cross_accumulate, @function
        .p2align 5
cross_accumulate:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* incoming: rdi=b, rsi=v, rdx=n, rcx=K, r8=u, r9=c                    */
        movq    %rdx, %rbp              /* rbp = n                            */
        movq    %rdi, %r12              /* r12 = b (advances)                 */
        movq    %r8,  %rdi              /* rdi = u (base, constant)           */
        /* r9 = c (base)  rsi = v (advances)  rcx = K column ptr (advances)    */

        movq    %rbp, %r10
        andq    $-4,  %r10              /* r10 = n & ~3  (vector elements)    */
        movq    %rbp, %r15
        andq    $3,   %r15              /* r15 = n & 3    (tail elements)     */

        movq    %rbp, %rbx              /* rbx = columns left                 */

.Lcol_loop:
        vbroadcastsd (%r12), %ymm0      /* ymm0 = b[j] x 4                    */
        addq    $8, %r12

        movq    %rdi, %r13              /* r13 = u pointer for this column    */
        movq    %r9,  %r14              /* r14 = c pointer for this column    */

        vxorpd  %ymm7,  %ymm7,  %ymm7   /* scalar dot accumulator             */
        vxorpd  %ymm15, %ymm15, %ymm15
        vxorpd  %ymm14, %ymm14, %ymm14

        movq    %r10, %rdx
        cmpq    $8, %rdx
        jb      .Lvec4

        .p2align 4
.Lvec8:
        vmovupd (%rcx),         %ymm1
        vmovupd 32(%rcx),       %ymm2
        vmovupd (%r13),         %ymm3
        vmovupd 32(%r13),       %ymm4
        vmovupd (%r14),         %ymm5
        vmovupd 32(%r14),       %ymm6

        vmulpd  %ymm0, %ymm1,   %ymm8   /* k * b[j]                           */
        vmulpd  %ymm0, %ymm2,   %ymm9
        vaddpd  %ymm8, %ymm3,   %ymm3   /* u += k * b[j]                      */
        vaddpd  %ymm9, %ymm4,   %ymm4
        vmovupd %ymm3, (%r13)
        vmovupd %ymm4, 32(%r13)

        vmulpd  %ymm1, %ymm5,   %ymm5   /* k * c                              */
        vmulpd  %ymm2, %ymm6,   %ymm6
        vaddpd  %ymm5, %ymm15,  %ymm15  /* accumulate dot product             */
        vaddpd  %ymm6, %ymm14,  %ymm14

        addq    $64, %rcx
        addq    $64, %r13
        addq    $64, %r14
        subq    $8,  %rdx
        cmpq    $8,  %rdx
        jae     .Lvec8

.Lvec4:
        testq   %rdx, %rdx
        jz      .Ltail
        vmovupd (%rcx),         %ymm1
        vmovupd (%r13),         %ymm3
        vmovupd (%r14),         %ymm5
        vmulpd  %ymm0, %ymm1,   %ymm8
        vaddpd  %ymm8, %ymm3,   %ymm3
        vmovupd %ymm3, (%r13)
        vmulpd  %ymm1, %ymm5,   %ymm5
        vaddpd  %ymm5, %ymm15,  %ymm15
        addq    $32, %rcx
        addq    $32, %r13
        addq    $32, %r14

.Ltail:
        movq    %r15, %rdx
        testq   %rdx, %rdx
        jz      .Ldot_sum
.Ltail_loop:
        vmovsd  (%rcx),         %xmm1
        vmovsd  (%r13),         %xmm3
        vmovsd  (%r14),         %xmm5
        vmulsd  %xmm0, %xmm1,   %xmm8
        vaddsd  %xmm8, %xmm3,   %xmm3
        vmovsd  %xmm3, (%r13)
        vmulsd  %xmm1, %xmm5,   %xmm5
        vaddsd  %xmm5, %xmm7,   %xmm7
        addq    $8, %rcx
        addq    $8, %r13
        addq    $8, %r14
        decq    %rdx
        jnz     .Ltail_loop

.Ldot_sum:
        /* horizontal sum of the dot product partials                          */
        vaddpd      %ymm14, %ymm15, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd      %xmm1, %xmm0, %xmm0
        vpermilpd   $1, %xmm0, %xmm1
        vaddsd      %xmm1, %xmm0, %xmm0
        vaddsd      %xmm7, %xmm0, %xmm0

        /* v[j] += sum                                                        */
        vmovsd      (%rsi), %xmm1
        vaddsd      %xmm0, %xmm1, %xmm1
        vmovsd      %xmm1, (%rsi)
        addq        $8, %rsi

        /* rcx already points at the next column                              */
        decq    %rbx
        jnz     .Lcol_loop

        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   cross_accumulate, .-cross_accumulate

        .section .note.GNU-stack,"",@progbits
