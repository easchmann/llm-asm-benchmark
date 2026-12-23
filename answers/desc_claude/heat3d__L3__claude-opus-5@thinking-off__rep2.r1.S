    .text
    .globl heat3d
    .type  heat3d, @function

/* void heat3d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * dst[i][j][k] = 0.25*src[i][j][k]
 *              + 0.125*( src[i-1][j][k] + src[i+1][j][k]
 *                      + src[i][j-1][k] + src[i][j+1][k]
 *                      + src[i][j][k-1] + src[i][j][k+1] )
 *
 * which is exactly src + 0.125*(second differences along i, j, k).
 */

/* stack frame layout (relative to %rbp, which is set up AFTER the
 * callee-saved pushes so the locals cannot overlap them)
 *  -8   tsteps
 * -16   n
 * -24   A
 * -32   B
 * -40   sj  = n*8
 * -48   si  = n*n*8
 * -56   cnt = n-2
 * -64   vcnt = (n-2) & ~3
 * -72   src
 * -80   dst
 * -88   return tag
 * -96   limit = n-1
 */

heat3d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $128, %rsp

    cmpq    $3, %rsi
    jl      .Ldone
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, -8(%rbp)
    movq    %rsi, -16(%rbp)
    movq    %rdx, -24(%rbp)
    movq    %rcx, -32(%rbp)

    movq    %rsi, %rax
    shlq    $3, %rax                /* sj = n*8 */
    movq    %rax, -40(%rbp)
    imulq   %rsi, %rax              /* si = n*n*8 */
    movq    %rax, -48(%rbp)

    movq    %rsi, %rax
    subq    $2, %rax
    movq    %rax, -56(%rbp)         /* cnt = n-2 */
    andq    $-4, %rax
    movq    %rax, -64(%rbp)         /* vcnt */

    movq    %rsi, %rax
    subq    $1, %rax
    movq    %rax, -96(%rbp)         /* limit = n-1 */

    vbroadcastsd .LC_eighth(%rip), %ymm14
    vbroadcastsd .LC_quarter(%rip), %ymm15

    movq    -8(%rbp), %r15          /* t */

.Ltime_loop:
    /* pass 1: A -> B */
    movq    -24(%rbp), %rax
    movq    %rax, -72(%rbp)
    movq    -32(%rbp), %rax
    movq    %rax, -80(%rbp)
    movq    $0, -88(%rbp)
    jmp     .Lsweep

.Lsweep_ret1:
    /* pass 2: B -> A */
    movq    -32(%rbp), %rax
    movq    %rax, -72(%rbp)
    movq    -24(%rbp), %rax
    movq    %rax, -80(%rbp)
    movq    $1, -88(%rbp)
    jmp     .Lsweep

.Lsweep_ret2:
    decq    %r15
    jnz     .Ltime_loop
    jmp     .Ldone

/* ---------------- sweep body ---------------- */
.Lsweep:
    movq    -72(%rbp), %r8          /* src base */
    movq    -80(%rbp), %r9          /* dst base */
    movq    -48(%rbp), %r10         /* si */
    movq    -40(%rbp), %r11         /* sj */

    movq    $1, %r12                /* i */

.Li_loop:
    cmpq    -96(%rbp), %r12
    jge     .Lsweep_done

    /* row base offset for (i, 1, 1) */
    movq    %r12, %rax
    imulq   %r10, %rax
    addq    %r11, %rax              /* + j*sj with j=1 */
    addq    $8, %rax                /* + k*8   with k=1 */

    leaq    (%r8,%rax), %rbx        /* src center ptr */
    leaq    (%r9,%rax), %r14        /* dst ptr */

    movq    $1, %r13                /* j */

.Lj_loop:
    cmpq    -96(%rbp), %r13
    jge     .Li_next

    xorq    %rdi, %rdi              /* k index within row */
    movq    -64(%rbp), %rsi         /* vcnt */
    testq   %rsi, %rsi
    jz      .Ltail_start

.Lk_vec:
    vmovupd (%rbx,%rdi,8), %ymm0            /* center */

    movq    %rbx, %rax
    subq    %r10, %rax
    vmovupd (%rax,%rdi,8), %ymm1            /* i-1 */
    movq    %rbx, %rax
    addq    %r10, %rax
    vmovupd (%rax,%rdi,8), %ymm2            /* i+1 */
    vaddpd  %ymm2, %ymm1, %ymm1

    movq    %rbx, %rax
    subq    %r11, %rax
    vmovupd (%rax,%rdi,8), %ymm2            /* j-1 */
    vaddpd  %ymm2, %ymm1, %ymm1
    movq    %rbx, %rax
    addq    %r11, %rax
    vmovupd (%rax,%rdi,8), %ymm2            /* j+1 */
    vaddpd  %ymm2, %ymm1, %ymm1

    vmovupd -8(%rbx,%rdi,8), %ymm2          /* k-1 */
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd 8(%rbx,%rdi,8), %ymm2           /* k+1 */
    vaddpd  %ymm2, %ymm1, %ymm1

    vmulpd  %ymm14, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm0, %ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%rdi,8)

    addq    $4, %rdi
    cmpq    %rsi, %rdi
    jb      .Lk_vec

.Ltail_start:
    movq    -56(%rbp), %rsi         /* cnt */
    cmpq    %rsi, %rdi
    jae     .Lj_next

.Lk_scalar:
    vmovsd  (%rbx,%rdi,8), %xmm0

    movq    %rbx, %rax
    subq    %r10, %rax
    vmovsd  (%rax,%rdi,8), %xmm1
    movq    %rbx, %rax
    addq    %r10, %rax
    vmovsd  (%rax,%rdi,8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    movq    %rbx, %rax
    subq    %r11, %rax
    vmovsd  (%rax,%rdi,8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    movq    %rbx, %rax
    addq    %r11, %rax
    vmovsd  (%rax,%rdi,8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    vmovsd  -8(%rbx,%rdi,8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  8(%rbx,%rdi,8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    vmulsd  %xmm14, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%rdi,8)

    incq    %rdi
    cmpq    %rsi, %rdi
    jb      .Lk_scalar

.Lj_next:
    addq    %r11, %rbx              /* advance one j row */
    addq    %r11, %r14
    incq    %r13
    jmp     .Lj_loop

.Li_next:
    incq    %r12
    jmp     .Li_loop

.Lsweep_done:
    cmpq    $0, -88(%rbp)
    je      .Lsweep_ret1
    jmp     .Lsweep_ret2

.Ldone:
    vzeroupper
    movq    %rbp, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   heat3d, .-heat3d

    .section .rodata
    .align 8
.LC_eighth:
    .double 0.125
.LC_quarter:
    .double 0.25

    .section .note.GNU-stack,"",@progbits
