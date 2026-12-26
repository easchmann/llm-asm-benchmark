/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * X86-64, System V ABI, GNU assembler (AT&T syntax), AVX (256-bit) + scalar.
 *
 * Both arrays are n x n x n, element (i,j,k) lives at i*n*n + j*n + k.
 * Per timestep the update is applied twice (first B from A, then A from B),
 * only for 1 <= i,j,k <= n-2.
 *
 * The whole work is done as 2*tsteps "passes"; before each pass the
 * source/destination pointers are swapped, so after an even number of passes
 * the final state ends up in the original buffer A, exactly like the C code.
 *
 * Evaluation of the C expression is replicated instruction for instruction
 * (c + c is bitwise identical to 2.0*c in IEEE-754, and 0.125 is a power of two,
 * so the rounding sequence is identical to the source expression).
 *
 * Stack frame (slots used while the innermost loops run):
 *   0(%rsp)  current A[i][j][0] pointer
 *   8(%rsp)  current B[i][j][0] pointer
 *  16(%rsp)  j loop counter
 *  24(%rsp)  i loop counter
 *  32(%rsp)  A[i][0][0] pointer
 *  40(%rsp)  B[i][0][0] pointer
 */

        .section .rodata
        .p2align 3
.LC0:
        .double 0.125

        .text
        .p2align 4,,15
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $48, %rsp

        /* incoming: rdi=tsteps rsi=n rdx=A rcx=B                          */
        movq    %rdi, %r15              /* pass counter (2*tsteps later)   */
        movq    %rsi, %rbx              /* n                               */
        movq    %rdx, %r12              /* src buffer (current read)       */
        movq    %rcx, %r13              /* dst buffer (current write)      */

        movq    %rsi, %rax
        shlq    $3, %rax                /* 8*n                             */
        movq    %rax, %r14              /* row stride                      */
        imulq   %rsi, %rax              /* 8*n*n                           */
        movq    %rax, %rbp              /* plane stride                    */

        vbroadcastsd .LC0(%rip), %ymm15 /* 0.125 in every lane             */

        addq    %r15, %r15              /* 2 passes per timestep           */

        .p2align 4
.Lpass:
        leaq    (%r12,%rbp,1), %rax     /* A[1][0][0]                      */
        movq    %rax, 32(%rsp)
        leaq    (%r13,%rbp,1), %rax     /* B[1][0][0]                      */
        movq    %rax, 40(%rsp)
        movq    %rbx, %rax
        subq    $2, %rax                /* n-2                             */
        movq    %rax, 24(%rsp)          /* i counter                       */

        .p2align 4
.Li_loop:
        movq    32(%rsp), %rax
        addq    %r14, %rax              /* skip j = 0 row                  */
        movq    %rax, (%rsp)            /* src row ptr                     */
        movq    40(%rsp), %rax
        addq    %r14, %rax
        movq    %rax, 8(%rsp)           /* dst row ptr                     */
        movq    %rbx, %rax
        subq    $2, %rax
        movq    %rax, 16(%rsp)          /* j counter                       */

        .p2align 4
.Lj_loop:
        /* set up the seven source/destination pointers of one row          */
        movq    (%rsp), %rdi            /* P = A[i][j][0]                  */
        movq    8(%rsp), %r9            /* Q = B[i][j][0]                  */

        movq    %rdi, %rsi
        subq    %rbp, %rsi
        addq    $8, %rsi                /* A[i-1][j][1]                    */
        movq    %rdi, %rdx
        addq    %rbp, %rdx
        addq    $8, %rdx                /* A[i+1][j][1]                    */
        movq    %rdi, %rcx
        subq    %r14, %rcx
        addq    $8, %rcx                /* A[i][j-1][1]                    */
        movq    %rdi, %r8
        addq    %r14, %r8
        addq    $8, %r8                 /* A[i][j+1][1]                    */
        addq    $8, %rdi                /* A[i][j][1]                      */
        addq    $8, %r9                 /* B[i][j][1]                      */

        movq    %rbx, %r10
        subq    $2, %r10                /* count = n-2                     */
        movq    %r10, %r11
        andq    $-4, %r11               /* vcount = count & ~3             */
        andq    $3, %r10                /* tail  = count & 3               */
        shrq    $2, %r11                /* vector iterations               */
        testq   %r11, %r11
        je      .Lscalar_entry

        .p2align 4
.Lvec_loop:
        vmovupd (%rdi),   %ymm0         /* c  = A[i][j][k..k+3]            */
        vmovupd -8(%rdi), %ymm1         /* km = A[i][j][k-1..k+2]          */
        vmovupd 8(%rdi),  %ymm2         /* kp = A[i][j][k+1..k+4]          */
        vmovupd (%rsi),   %ymm3         /* im = A[i-1][j][k..k+3]          */
        vmovupd (%rdx),   %ymm4         /* ip = A[i+1][j][k..k+3]          */
        vmovupd (%rcx),   %ymm5         /* jm = A[i][j-1][k..k+3]          */
        vmovupd (%r8),    %ymm6         /* jp = A[i][j+1][k..k+3]          */

        /* (up - 2*c) + down , evaluated in exactly the C order             */
        vaddpd  %ymm0, %ymm0, %ymm7     /* 2*c                             */
        vsubpd  %ymm7, %ymm4, %ymm4     /* ip - 2c                         */
        vaddpd  %ymm3, %ymm4, %ymm4
        vsubpd  %ymm7, %ymm6, %ymm6     /* jp - 2c                         */
        vaddpd  %ymm5, %ymm6, %ymm6
        vsubpd  %ymm7, %ymm2, %ymm2     /* kp - 2c                         */
        vaddpd  %ymm1, %ymm2, %ymm2

        vmulpd  %ymm15, %ymm4, %ymm4    /* 0.125 * (...)                   */
        vmulpd  %ymm15, %ymm6, %ymm6
        vmulpd  %ymm15, %ymm2, %ymm2

        vaddpd  %ymm4, %ymm0, %ymm0     /* A + s1 + s2 + s3                */
        vaddpd  %ymm6, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0

        vmovupd %ymm0, (%r9)            /* B[i][j][k..k+3]                 */

        addq    $32, %rdi
        addq    $32, %rsi
        addq    $32, %rdx
        addq    $32, %rcx
        addq    $32, %r8
        addq    $32, %r9
        decq    %r11
        jne     .Lvec_loop

        .p2align 4
.Lscalar_entry:
        testq   %r10, %r10
        je      .Lj_next

        .p2align 4
.Lscalar_loop:
        vmovsd  (%rdi),   %xmm0
        vmovsd  -8(%rdi), %xmm1
        vmovsd  8(%rdi),  %xmm2
        vmovsd  (%rsi),   %xmm3
        vmovsd  (%rdx),   %xmm4
        vmovsd  (%rcx),   %xmm5
        vmovsd  (%r8),    %xmm6

        vaddsd  %xmm0, %xmm0, %xmm7
        vsubsd  %xmm7, %xmm4, %xmm4
        vaddsd  %xmm3, %xmm4, %xmm4
        vsubsd  %xmm7, %xmm6, %xmm6
        vaddsd  %xmm5, %xmm6, %xmm6
        vsubsd  %xmm7, %xmm2, %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2

        vmulsd  %xmm15, %xmm4, %xmm4
        vmulsd  %xmm15, %xmm6, %xmm6
        vmulsd  %xmm15, %xmm2, %xmm2

        vaddsd  %xmm4, %xmm0, %xmm0
        vaddsd  %xmm6, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0

        vmovsd  %xmm0, (%r9)

        addq    $8, %rdi
        addq    $8, %rsi
        addq    $8, %rdx
        addq    $8, %rcx
        addq    $8, %r8
        addq    $8, %r9
        decq    %r10
        jne     .Lscalar_loop

.Lj_next:
        movq    (%rsp), %rax            /* next row of this pair           */
        addq    %r14, %rax
        movq    %rax, (%rsp)
        movq    8(%rsp), %rax
        addq    %r14, %rax
        movq    %rax, 8(%rsp)
        movq    16(%rsp), %rax
        decq    %rax
        movq    %rax, 16(%rsp)
        jne     .Lj_loop

        movq    32(%rsp), %rax          /* next i plane                    */
        addq    %rbp, %rax
        movq    %rax, 32(%rsp)
        movq    40(%rsp), %rax
        addq    %rbp, %rax
        movq    %rax, 40(%rsp)
        movq    24(%rsp), %rax
        decq    %rax
        movq    %rax, 24(%rsp)
        jne     .Li_loop

        xchgq   %r12, %r13             /* swap source and destination      */
        decq    %r15
        jne     .Lpass

        vzeroupper
        addq    $48, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   heat3d, .-heat3d
