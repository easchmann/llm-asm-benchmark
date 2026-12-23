/* call-id: 586818
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 *   for (t = 0; t < tsteps; t++) {
 *     for (i = 1; i < n-1; i++)
 *       for (j = 1; j < n-1; j++)
 *         B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i+1][j]+A[i-1][j]);
 *     for (i = 1; i < n-1; i++)
 *       for (j = 1; j < n-1; j++)
 *         A[i][j] = 0.2*(B[i][j]+B[i][j-1]+B[i][j+1]+B[i+1][j]+B[i-1][j]);
 *   }
 *
 * The two half-steps are identical apart from the source/destination
 * pointers, so one kernel is executed twice per time step with the
 * pointers exchanged in between.
 *
 * Register usage inside the kernel:
 *   rdi = src base      rsi = dst base
 *   rbx = n*8 (row stride in bytes)
 *   r11 = n-1   (exclusive bound for j, also row count helper)
 *   r13 = n-4   (bound for the 4-wide vector loop)
 *   r14 = n-8   (bound for the 8-wide vector loop)
 *   r8  = src row i-1   r9 = src row i   r10 = src row i+1
 *   r12 = dst row i
 *   rax = remaining interior rows        rcx = j
 *   rbp = remaining time steps           edx = remaining half-steps
 *   ymm15 = 0.2 broadcast
 */

    .section .rodata
    .align 8
.Lc02:
    .quad 0x3FC999999999999A          /* 0.2 */

    .text
    .globl jacobi2d
    .type  jacobi2d,@function
jacobi2d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi
    jle     .Lret                     /* tsteps <= 0 : nothing to do */
    cmpq    $3, %rsi
    jl      .Lret                     /* n < 3 : no interior points  */

    movq    %rdi, %rbp                /* time step counter           */

    movq    %rsi, %rbx
    shlq    $3, %rbx                  /* stride = n*8 bytes          */
    leaq    -1(%rsi), %r11            /* n-1                         */
    leaq    -4(%rsi), %r13            /* n-4                         */
    leaq    -8(%rsi), %r14            /* n-8                         */

    movq    %rdx, %rdi                /* src = A                     */
    movq    %rcx, %rsi                /* dst = B                     */

    vbroadcastsd .Lc02(%rip), %ymm15

    .align 16
.Ltstep:
    movl    $2, %edx                  /* two half steps per time step */

    .align 16
.Lphase:
    movq    %rdi, %r8                 /* src row 0   (i-1 for i=1)   */
    leaq    (%rdi,%rbx), %r9          /* src row 1   (i)             */
    leaq    (%r9,%rbx), %r10          /* src row 2   (i+1)           */
    leaq    (%rsi,%rbx), %r12         /* dst row 1                   */
    movq    %r11, %rax
    decq    %rax                      /* number of interior rows n-2 */

    .align 16
.Lrow:
    movq    $1, %rcx                  /* j = 1                       */
    cmpq    %r14, %rcx
    jge     .Lv4chk

    .align 16
.Lv8:
    vmovupd (%r9,%rcx,8), %ymm0
    vmovupd 32(%r9,%rcx,8), %ymm1
    vaddpd  -8(%r9,%rcx,8), %ymm0, %ymm0
    vaddpd  24(%r9,%rcx,8), %ymm1, %ymm1
    vaddpd  8(%r9,%rcx,8), %ymm0, %ymm0
    vaddpd  40(%r9,%rcx,8), %ymm1, %ymm1
    vaddpd  (%r10,%rcx,8), %ymm0, %ymm0
    vaddpd  32(%r10,%rcx,8), %ymm1, %ymm1
    vaddpd  (%r8,%rcx,8), %ymm0, %ymm0
    vaddpd  32(%r8,%rcx,8), %ymm1, %ymm1
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmovupd %ymm0, (%r12,%rcx,8)
    vmovupd %ymm1, 32(%r12,%rcx,8)
    addq    $8, %rcx
    cmpq    %r14, %rcx
    jl      .Lv8

.Lv4chk:
    cmpq    %r13, %rcx
    jge     .Lsclchk

    .align 16
.Lv4:
    vmovupd (%r9,%rcx,8), %ymm0
    vaddpd  -8(%r9,%rcx,8), %ymm0, %ymm0
    vaddpd  8(%r9,%rcx,8), %ymm0, %ymm0
    vaddpd  (%r10,%rcx,8), %ymm0, %ymm0
    vaddpd  (%r8,%rcx,8), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%rcx,8)
    addq    $4, %rcx
    cmpq    %r13, %rcx
    jl      .Lv4

.Lsclchk:
    cmpq    %r11, %rcx
    jge     .Lrowend

    .align 16
.Lscl:
    vmovsd  (%r9,%rcx,8), %xmm0
    vaddsd  -8(%r9,%rcx,8), %xmm0, %xmm0
    vaddsd  8(%r9,%rcx,8), %xmm0, %xmm0
    vaddsd  (%r10,%rcx,8), %xmm0, %xmm0
    vaddsd  (%r8,%rcx,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%rcx,8)
    incq    %rcx
    cmpq    %r11, %rcx
    jl      .Lscl

.Lrowend:
    addq    %rbx, %r8
    addq    %rbx, %r9
    addq    %rbx, %r10
    addq    %rbx, %r12
    decq    %rax
    jnz     .Lrow

    xchgq   %rdi, %rsi                /* swap source and destination */
    decl    %edx
    jnz     .Lphase

    decq    %rbp
    jnz     .Ltstep

.Lret:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size jacobi2d, .-jacobi2d
    .section .note.GNU-stack,"",@progbits
