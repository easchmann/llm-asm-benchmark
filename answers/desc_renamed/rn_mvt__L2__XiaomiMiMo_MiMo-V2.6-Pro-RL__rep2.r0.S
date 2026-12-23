/* cross_accumulate
   void cross_accumulate(const double *b, double *v, long n,
                         const double *K, double *u, const double *c);

   Computes:  u += K b   and   v += K^T c
   K is n x n column-major: K[i,j] == K[j*n + i].
   System V AMD64 ABI:
       %rdi = b, %rsi = v, %rdx = n, %rcx = K, %r8 = u, %r9 = c
*/

        .text
        .globl  cross_accumulate
        .type   cross_accumulate, @function
        .p2align 4

cross_accumulate:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* ---------- v += K^T c ---------- */
        /* v[j] = sum_i K[i,j]*c[i] = dot(column j of K, c)   */
        movq    %rcx, %r10          /* walking pointer through columns of K */
        movq    %rsi, %r11          /* walking pointer through v            */
        movq    %rdx, %r12          /* remaining columns                    */

.Lcol_loop:
        vxorpd  %ymm0, %ymm0, %ymm0 /* 4 accumulators for 32 groups */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %xmm6, %xmm6, %xmm6 /* scalar tail accumulator     */

        movq    %r9,  %r14          /* walking pointer through c   */
        movq    %rdx, %r13          /* remaining rows              */

.Lvec32:
        cmpq    $32, %r13
        jl      .Lvec8

        vmovupd (%r10),       %ymm4
        vmovupd (%r14),       %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        vmovupd 32(%r10),     %ymm4
        vmovupd 32(%r14),     %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1

        vmovupd 64(%r10),     %ymm4
        vmovupd 64(%r14),     %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2

        vmovupd 96(%r10),     %ymm4
        vmovupd 96(%r14),     %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3

        addq    $256, %r10
        addq    $256, %r14
        subq    $32,  %r13
        jmp     .Lvec32

.Lvec8:
        cmpq    $8, %r13
        jl      .Lscalar

        vmovupd (%r10),  %ymm4
        vmovupd (%r14),  %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        addq    $64, %r10
        addq    $64, %r14
        subq    $8,  %r13
        jmp     .Lvec8

.Lscalar:
        testq   %r13, %r13
        jz      .Lreduce

        vmovsd  (%r10), %xmm4
        vmovsd  (%r14), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm6, %xmm6

        addq    $8, %r10
        addq    $8, %r14
        decq    %r13
        jmp     .Lscalar

.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        vextractf128 $1, %ymm0, %xmm4
        vaddpd  %xmm4, %xmm0, %xmm0
        vshufpd $1, %xmm0, %xmm0, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        vaddsd  %xmm6, %xmm0, %xmm0

        vaddsd  (%r11), %xmm0, %xmm0
        vmovsd  %xmm0, (%r11)

        addq    $8, %r11
        decq    %r12
        jnz     .Lcol_loop

        /* ---------- u += K b ---------- */
        /* u[i] += sum_j K[i,j]*b[j] = sum_j b[j] * K[j*n + i]  */
        movq    %rdx, %r14
        shlq    $3,   %r14          /* r14 = 8*n : stride between K columns */
        movq    %r8,  %r11          /* walking pointer through u            */
        movq    %rcx, %r10          /* K pointer of current 32-row block    */
        movq    %rdx, %rbx          /* remaining rows                       */

.Lu_blk32:
        cmpq    $32, %rbx
        jl      .Lu_blk8

        vmovupd (%r11),      %ymm0
        vmovupd 32(%r11),    %ymm1
        vmovupd 64(%r11),    %ymm2
        vmovupd 96(%r11),    %ymm3

        movq    %r10, %r13          /* walking pointer through K */
        movq    %rdi, %r12          /* walking pointer through b */
        movq    %rdx, %r15          /* remaining columns         */

.Lu_blk32_j:
        vbroadcastsd (%r12), %ymm4

        vmulpd  (%r13),      %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmulpd  32(%r13),    %ymm4, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        vmulpd  64(%r13),    %ymm4, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmulpd  96(%r13),    %ymm4, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3

        addq    $8,  %r12
        addq    %r14, %r13
        decq    %r15
        jnz     .Lu_blk32_j

        vmovupd %ymm0, (%r11)
        vmovupd %ymm1, 32(%r11)
        vmovupd %ymm2, 64(%r11)
        vmovupd %ymm3, 96(%r11)

        addq    $256, %r11
        addq    $256, %r10
        subq    $32,  %rbx
        jmp     .Lu_blk32

.Lu_blk8:
        cmpq    $8, %rbx
        jl      .Lu_rows

        vmovupd (%r11), %ymm0

        movq    %r10, %r13
        movq    %rdi, %r12
        movq    %rdx, %r15

.Lu_blk8_j:
        vbroadcastsd (%r12), %ymm4
        vmulpd  (%r13), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0

        addq    $8,   %r12
        addq    %r14, %r13
        decq    %r15
        jnz     .Lu_blk8_j

        vmovupd %ymm0, (%r11)

        addq    $64, %r11
        addq    $64, %r10
        subq    $8,  %rbx
        jmp     .Lu_blk8

.Lu_rows:
        testq   %rbx, %rbx
        jz      .Ldone

.Lu_row:
        vxorpd  %xmm0, %xmm0, %xmm0

        movq    %r10, %r13
        movq    %rdi, %r12
        movq    %rdx, %r15

.Lu_row_j:
        vmovsd  (%r13), %xmm1
        vmulsd  (%r12), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        addq    $8,   %r12
        addq    %r14, %r13
        decq    %r15
        jnz     .Lu_row_j

        vaddsd  (%r11), %xmm0, %xmm0
        vmovsd  %xmm0, (%r11)

        addq    $8, %r11
        addq    $8, %r10
        decq    %rbx
        jnz     .Lu_row

.Ldone:
        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   cross_accumulate, .-cross_accumulate
