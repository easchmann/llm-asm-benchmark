/* mvt: x1[i] += sum_j A[i][j]*y_1[j] ; x2[i] += sum_j A[j][i]*y_2[j]        */
/* x86-64, AT&T syntax, System V ABI, SSE2/AVX/AVX2 only                      */

        .text
        .p2align 4
        .globl  mvt
        .type   mvt, @function
mvt:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* n                                  */
        movq    %r9,  %r13              /* A base                             */
        movq    %rdi, %r14
        salq    $3,   %r14              /* nB = 8*n : row stride of A         */
        movq    %rsi, %r15              /* x1 (running pointer)               */
        movq    %rdx, %rbx              /* x2 (saved for pass 2)              */
        movq    %r8,  %rdx              /* y_2 base (kept all through pass 1) */
        /* rcx = y_1 base (kept all through pass 1)                            */
        movq    %r12, %r10
        shrq    $3,   %r10              /* 8-wide iterations per row          */

/* ------------------------------------------------------------------ */
/* Pass 1: rows : x1[i] += dot(row i, y_1)                            */
/* ------------------------------------------------------------------ */
        movq    %r13, %rax              /* current row base                   */
        movq    %r12, %rdi              /* rows left                          */
.Lrow:
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %xmm6, %xmm6, %xmm6     /* tail accumulator                   */
        movq    %rax, %r8               /* j pointer into the row             */
        movq    %rcx, %rsi              /* j pointer into y_1                 */
        movq    %r10, %r9               /* 8-wide loop count                  */
        testq   %r9, %r9
        jz      .Lrow_rem4

.Lrow8:
        vmovupd (%r8), %ymm2
        vmovupd (%rsi), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd 32(%r8), %ymm4
        vmovupd 32(%rsi), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        addq    $64, %r8
        addq    $64, %rsi
        decq    %r9
        jnz     .Lrow8

.Lrow_rem4:
        testb   $4, %r12b
        jz      .Lrow_rem2
        vmovupd (%r8), %ymm2
        vmovupd (%rsi), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %r8
        addq    $32, %rsi

.Lrow_rem2:
        testb   $2, %r12b
        jz      .Lrow_rem1
        vmovupd (%r8), %xmm2
        vmovupd (%rsi), %xmm3
        vmulpd  %xmm3, %xmm2, %xmm2
        vaddpd  %xmm2, %xmm6, %xmm6
        addq    $16, %r8
        addq    $16, %rsi

.Lrow_rem1:
        testb   $1, %r12b
        jz      .Lrow_red
        vmovsd  (%r8), %xmm2
        vmovsd  (%rsi), %xmm3
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm6, %xmm6

.Lrow_red:
        vaddpd      %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd      %xmm1, %xmm0, %xmm0
        vunpckhpd   %xmm1, %xmm0, %xmm1
        vaddsd      %xmm1, %xmm0, %xmm0
        vunpckhpd   %xmm6, %xmm6, %xmm7
        vaddsd      %xmm7, %xmm6, %xmm6
        vaddsd      %xmm6, %xmm0, %xmm0
        vaddsd      (%r15), %xmm0, %xmm0
        vmovsd      %xmm0, (%r15)

        addq    %r14, %rax              /* next row of A                      */
        addq    $8,   %r15              /* next element of x1                 */
        decq    %rdi
        jnz     .Lrow

/* ------------------------------------------------------------------ */
/* Pass 2: columns : x2[i] += sum_j A[j][i]*y_2[j]                    */
/* ------------------------------------------------------------------ */
        movq    %rbx, %r15              /* x2 running pointer                 */
        movq    %r13, %r10              /* A + b*32 (current 4-column block)  */
        movq    %r12, %rdi
        shrq    $2,   %rdi              /* n>>2 blocks of 4 columns           */
        testq   %rdi, %rdi
        jz      .Ltail2

.Lblk:
        vmovupd (%r15), %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        movq    %r10, %rax              /* A pointer at block, rows advance   */
        movq    %rdx, %rsi              /* y_2 pointer                        */
        movq    %r12, %r8
        shrq    $1,   %r8               /* (n>>1) pairs of rows               */
        testq   %r8, %r8
        jz      .Lblk_last

.Lblk2:
        vmovupd     (%rax), %ymm2
        vbroadcastsd (%rsi), %ymm3
        vmulpd      %ymm3, %ymm2, %ymm2
        vaddpd      %ymm2, %ymm0, %ymm0
        vmovupd     (%rax,%r14,1), %ymm4
        vbroadcastsd 8(%rsi), %ymm5
        vmulpd      %ymm5, %ymm4, %ymm4
        vaddpd      %ymm4, %ymm1, %ymm1
        addq    %r14, %rax
        addq    %r14, %rax
        addq    $16,  %rsi
        decq    %r8
        jnz     .Lblk2

.Lblk_last:
        testb   $1, %r12b               /* odd n : one extra row              */
        jz      .Lblk_store
        vmovupd     (%rax), %ymm2
        vbroadcastsd (%rsi), %ymm3
        vmulpd      %ymm3, %ymm2, %ymm2
        vaddpd      %ymm2, %ymm0, %ymm0

.Lblk_store:
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%r15)
        addq    $32, %r15
        addq    $32, %r10
        decq    %rdi
        jnz     .Lblk

/* two trailing columns */
.Ltail2:
        testb   $2, %r12b
        jz      .Ltail1
        vmovupd (%r15), %xmm0
        movq    %r10, %rax
        movq    %rdx, %rsi
        movq    %r12, %r8
.Lt2loop:
        vmovupd     (%rax), %xmm2
        vmovsd      (%rsi), %xmm3
        vpermilpd   $0, %xmm3, %xmm3    /* duplicate y_2[j] into both lanes   */
        vmulpd      %xmm3, %xmm2, %xmm2
        vaddpd      %xmm2, %xmm0, %xmm0
        addq    %r14, %rax
        addq    $8,   %rsi
        decq    %r8
        jnz     .Lt2loop
        vmovupd %xmm0, (%r15)
        addq    $16, %r15
        addq    $16, %r10

/* one trailing column (n odd) */
.Ltail1:
        testb   $1, %r12b
        jz      .Ldone
        vmovsd  (%r15), %xmm6
        movq    %r10, %rax
        movq    %rdx, %rsi
        movq    %r12, %r8
.Lt1loop:
        vmovsd  (%rax), %xmm2
        vmulsd  (%rsi), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm6, %xmm6
        addq    %r14, %rax
        addq    $8,   %rsi
        decq    %r8
        jnz     .Lt1loop
        vmovsd  %xmm6, (%r15)

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   mvt, .-mvt
