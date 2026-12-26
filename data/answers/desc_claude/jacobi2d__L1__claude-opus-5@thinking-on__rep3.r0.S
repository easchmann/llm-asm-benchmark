/* jacobi2d: x86-64 (SysV) AVX implementation
 *
 *   void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 *   repeat tsteps times:
 *       B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i+1][j]+A[i-1][j])
 *       A[i][j] = 0.2*(B[i][j]+B[i][j-1]+B[i][j+1]+B[i+1][j]+B[i-1][j])
 *   for 1 <= i,j <= n-2.
 *
 * The two sweeps are identical up to a swap of the source/destination
 * pointers, so one kernel is executed twice per time step with the
 * pointers exchanged in between (returning to the original assignment).
 * Source and destination never alias, hence the j loop can be
 * vectorized freely (4 or 8 doubles per iteration, unaligned loads).
 */

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function
    .align  16
jacobi2d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15              /* tsteps                     */
    testq   %r15, %r15
    jle     .Ldone
    movq    %rsi, %r14              /* n                          */
    cmpq    $3, %r14
    jl      .Ldone

    movq    %rdx, %r8               /* src = A                    */
    movq    %rcx, %r9               /* dst = B                    */

    movq    %r14, %r11
    subq    $2, %r11                /* m = n-2 interior per row   */

    movq    %r14, %r12
    shlq    $3, %r12                /* rowbytes = n*8             */

    vbroadcastsd .Lk02(%rip), %ymm15   /* 0.2 in all lanes        */

/* ---------------------------------------------------------------- */
.Ltloop:
    movl    $2, %r13d               /* two sweeps per time step   */

.Lphase:
    /* ---- sweep: dst[i][j] = 0.2*(...src...) ------------------- */
    movq    %r8,  %rbp              /* center row base, i = 1     */
    addq    %r12, %rbp
    movq    %r9,  %rdi              /* output row base, i = 1     */
    addq    %r12, %rdi
    movq    %r11, %rbx              /* row counter = m            */

    .align  16
.Lirow:
    leaq    8(%rbp), %rsi           /* &src[i][1]                 */
    movq    %rsi, %r10
    subq    %r12, %r10              /* &src[i-1][1]               */
    movq    %rsi, %rdx
    addq    %r12, %rdx              /* &src[i+1][1]               */

    xorl    %eax, %eax              /* j offset (elements)        */
    movq    %r11, %rcx
    subq    $8, %rcx
    js      .Ltail4

    .align  16
.Lvec8:
    vmovupd (%rsi,%rax,8), %ymm0
    vmovupd 32(%rsi,%rax,8), %ymm1
    vaddpd  -8(%rsi,%rax,8), %ymm0, %ymm0
    vaddpd  24(%rsi,%rax,8), %ymm1, %ymm1
    vaddpd  8(%rsi,%rax,8), %ymm0, %ymm0
    vaddpd  40(%rsi,%rax,8), %ymm1, %ymm1
    vaddpd  (%rdx,%rax,8), %ymm0, %ymm0
    vaddpd  32(%rdx,%rax,8), %ymm1, %ymm1
    vaddpd  (%r10,%rax,8), %ymm0, %ymm0
    vaddpd  32(%r10,%rax,8), %ymm1, %ymm1
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmovupd %ymm0, 8(%rdi,%rax,8)
    vmovupd %ymm1, 40(%rdi,%rax,8)
    addq    $8, %rax
    subq    $8, %rcx
    jns     .Lvec8

.Ltail4:
    addq    $4, %rcx                /* rcx = remaining - 4        */
    js      .Ltail1

.Lvec4:
    vmovupd (%rsi,%rax,8), %ymm0
    vaddpd  -8(%rsi,%rax,8), %ymm0, %ymm0
    vaddpd  8(%rsi,%rax,8), %ymm0, %ymm0
    vaddpd  (%rdx,%rax,8), %ymm0, %ymm0
    vaddpd  (%r10,%rax,8), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rdi,%rax,8)
    addq    $4, %rax
    subq    $4, %rcx
    jns     .Lvec4

.Ltail1:
    addq    $4, %rcx                /* rcx = remaining (0..3)     */
    jz      .Lrowdone

.Lsc:
    vmovsd  (%rsi,%rax,8), %xmm0
    vaddsd  -8(%rsi,%rax,8), %xmm0, %xmm0
    vaddsd  8(%rsi,%rax,8), %xmm0, %xmm0
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0
    vaddsd  (%r10,%rax,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rdi,%rax,8)
    addq    $1, %rax
    subq    $1, %rcx
    jnz     .Lsc

.Lrowdone:
    addq    %r12, %rbp
    addq    %r12, %rdi
    subq    $1, %rbx
    jnz     .Lirow

    /* ---- swap source and destination ------------------------- */
    xchgq   %r8, %r9
    subq    $1, %r13
    jnz     .Lphase

    subq    $1, %r15
    jnz     .Ltloop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align  8
.Lk02:
    .quad   0x3fc999999999999a      /* 0.2 */

    .section .note.GNU-stack,"",@progbits
