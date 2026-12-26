        .text
        .globl  trmm
        .type   trmm, @function

/* void trmm(long m, long n, double alpha, const double *A, double *B)
 *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *
 * for i = 0..m-1:
 *     for j = 0..n-1:
 *         acc = B[i*n+j]
 *         for k = i+1..m-1: acc += A[k*m+i] * B[k*n+j]
 *         B[i*n+j] = alpha * acc
 *
 * Row i reads only rows k > i of B, which are untouched when i runs
 * upward, so the update can be done in place in ascending i order.
 */

trmm:
        testq   %rdi, %rdi
        jle     .Lret
        testq   %rsi, %rsi
        jle     .Lret

        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r8               /* m                        */
        movq    %rsi, %r9               /* n                        */
        movq    %rdx, %r10              /* A                        */
        movq    %rcx, %r11              /* B                        */

        vbroadcastsd %xmm0, %ymm15      /* alpha in all lanes       */

        leaq    0(,%r9,8), %r12         /* n*8  : B row stride      */
        leaq    0(,%r8,8), %r13         /* m*8  : A row stride      */

        xorl    %ebx, %ebx              /* i = 0                    */
        movq    %r11, %r14              /* &B[i*n]                  */
        movq    %r10, %r15              /* &A[i*m + i]              */

/* ---------------------------------------------------------------- */
.Louter:
        /* kcount = m - i - 1 ; A[k*m+i] walks from %r15 + m*8      */
        movq    %r8, %rcx
        subq    %rbx, %rcx
        decq    %rcx
        movq    %rcx, -8(%rsp)          /* spill kcount (red zone)  */

        xorl    %edi, %edi              /* j = 0                    */

        /* ---------------- 8 doubles per iteration --------------- */
        movq    %r9, %rsi
        andq    $-8, %rsi               /* n8 = n & ~7              */
        je      .Lj4_setup

.Lj8:
        vmovupd (%r14,%rdi,8), %ymm0
        vmovupd 32(%r14,%rdi,8), %ymm1

        movq    -8(%rsp), %rbp
        testq   %rbp, %rbp
        jle     .Lj8_scale

        leaq    (%r15,%r13), %rdx       /* &A[(i+1)*m + i]          */
        leaq    (%r14,%r12), %rax
        leaq    (%rax,%rdi,8), %rax     /* &B[(i+1)*n + j]          */

.Lj8_k:
        vbroadcastsd (%rdx), %ymm2
        vmulpd  (%rax), %ymm2, %ymm3
        vmulpd  32(%rax), %ymm2, %ymm4
        vaddpd  %ymm3, %ymm0, %ymm0
        vaddpd  %ymm4, %ymm1, %ymm1
        addq    %r13, %rdx
        addq    %r12, %rax
        decq    %rbp
        jnz     .Lj8_k

.Lj8_scale:
        vmulpd  %ymm15, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm1, %ymm1
        vmovupd %ymm0, (%r14,%rdi,8)
        vmovupd %ymm1, 32(%r14,%rdi,8)

        addq    $8, %rdi
        cmpq    %rsi, %rdi
        jb      .Lj8

        /* ---------------- 4 doubles ---------------------------- */
.Lj4_setup:
        movq    %r9, %rsi
        andq    $-4, %rsi               /* n4 = n & ~3              */
        cmpq    %rsi, %rdi
        jae     .Lj1_setup

.Lj4:
        vmovupd (%r14,%rdi,8), %ymm0

        movq    -8(%rsp), %rbp
        testq   %rbp, %rbp
        jle     .Lj4_scale

        leaq    (%r15,%r13), %rdx
        leaq    (%r14,%r12), %rax
        leaq    (%rax,%rdi,8), %rax

.Lj4_k:
        vbroadcastsd (%rdx), %ymm2
        vmulpd  (%rax), %ymm2, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        addq    %r13, %rdx
        addq    %r12, %rax
        decq    %rbp
        jnz     .Lj4_k

.Lj4_scale:
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r14,%rdi,8)

        addq    $4, %rdi
        cmpq    %rsi, %rdi
        jb      .Lj4

        /* ---------------- scalar remainder --------------------- */
.Lj1_setup:
        cmpq    %r9, %rdi
        jae     .Lnexti

.Lj1:
        vmovsd  (%r14,%rdi,8), %xmm0

        movq    -8(%rsp), %rbp
        testq   %rbp, %rbp
        jle     .Lj1_scale

        leaq    (%r15,%r13), %rdx
        leaq    (%r14,%r12), %rax
        leaq    (%rax,%rdi,8), %rax

.Lj1_k:
        vmovsd  (%rdx), %xmm2
        vmulsd  (%rax), %xmm2, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0
        addq    %r13, %rdx
        addq    %r12, %rax
        decq    %rbp
        jnz     .Lj1_k

.Lj1_scale:
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r14,%rdi,8)

        incq    %rdi
        cmpq    %r9, %rdi
        jb      .Lj1

/* ---------------------------------------------------------------- */
.Lnexti:
        addq    %r12, %r14              /* B row  += n*8            */
        addq    %r13, %r15              /* A      += m*8 ...        */
        addq    $8, %r15                /*         ... and +1 col   */
        incq    %rbx
        cmpq    %r8, %rbx
        jb      .Louter

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

.Lret:
        ret
        .size   trmm, .-trmm
        .section .note.GNU-stack,"",@progbits
