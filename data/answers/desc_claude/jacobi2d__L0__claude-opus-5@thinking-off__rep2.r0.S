/* jacobi2d: 2-D Jacobi stencil, x86-64 / AVX, System V ABI
 *
 *   void jacobi2d(long tsteps, long n, double *A, double *B)
 *     rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Each sweep writes dst[i][j] = 0.2*(((( s[i][j] + s[i][j-1] ) + s[i][j+1])
 *                                      + s[i+1][j]) + s[i-1][j])
 * for 1 <= i,j <= n-2, keeping the reference summation order so results are
 * bit-identical with the scalar C code.
 */
    .text
    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi              /* tsteps <= 0 -> nothing to do */
    jle     .Ldone
    cmpq    $3, %rsi                /* n < 3 -> no interior points  */
    jl      .Ldone

    movq    %rdi, %r15              /* t counter                     */
    movq    %rsi, %r14              /* n                             */
    movq    %rdx, %r12              /* A                             */
    movq    %rcx, %r13              /* B                             */
    leaq    -1(%r14), %rbx          /* n-1 : exclusive bound for i   */

    vbroadcastsd .Lc02(%rip), %ymm15        /* {0.2,0.2,0.2,0.2}     */

.Ltstep:
    movq    %r12, %rdi              /* src = A                       */
    movq    %r13, %rsi              /* dst = B                       */
    call    .Lsweep

    movq    %r13, %rdi              /* src = B                       */
    movq    %r12, %rsi              /* dst = A                       */
    call    .Lsweep

    decq    %r15
    jnz     .Ltstep

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

/* ------------------------------------------------------------------
 * Internal subroutine (local to this function, no external calls).
 *   in : rdi = src base, rsi = dst base
 *        r14 = n, rbx = n-1, ymm15 = 0.2 broadcast
 *   clobbers: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11,
 *             xmm/ymm0-4
 * ------------------------------------------------------------------ */
.Lsweep:
    movq    %r14, %r11
    shlq    $3, %r11                /* row stride in bytes = n*8     */

    leaq    (%rdi,%r11), %r9        /* src row i, i = 1               */
    leaq    (%rsi,%r11), %r10       /* dst row i, i = 1               */
    movl    $1, %r8d                /* i = 1                          */

.Lrow:
    cmpq    %rbx, %r8
    jge     .Lsweep_ret

    movq    %r9, %rdi               /* up   = src row (i-1)           */
    subq    %r11, %rdi
    leaq    (%r9,%r11), %rsi        /* down = src row (i+1)           */

    movl    $1, %ecx                /* j = 1                          */
    movq    %r14, %rdx
    subq    $2, %rdx                /* remaining interior count = n-2 */

    cmpq    $4, %rdx
    jl      .Lscalar_j

/* ---- 4 doubles per iteration ------------------------------------ */
    .p2align 4
.Lvec_j:
    vmovupd (%r9,%rcx,8), %ymm0             /* s[i][j]        */
    vaddpd  -8(%r9,%rcx,8), %ymm0, %ymm0    /* + s[i][j-1]    */
    vaddpd  8(%r9,%rcx,8), %ymm0, %ymm0     /* + s[i][j+1]    */
    vaddpd  (%rsi,%rcx,8), %ymm0, %ymm0     /* + s[i+1][j]    */
    vaddpd  (%rdi,%rcx,8), %ymm0, %ymm0     /* + s[i-1][j]    */
    vmulpd  %ymm15, %ymm0, %ymm0            /* * 0.2          */
    vmovupd %ymm0, (%r10,%rcx,8)

    addq    $4, %rcx
    subq    $4, %rdx
    cmpq    $4, %rdx
    jge     .Lvec_j

/* ---- scalar remainder ------------------------------------------- */
.Lscalar_j:
    testq   %rdx, %rdx
    jle     .Lrow_next

    .p2align 4
.Lscalar_loop:
    vmovsd  (%r9,%rcx,8), %xmm0
    vaddsd  -8(%r9,%rcx,8), %xmm0, %xmm0
    vaddsd  8(%r9,%rcx,8), %xmm0, %xmm0
    vaddsd  (%rsi,%rcx,8), %xmm0, %xmm0
    vaddsd  (%rdi,%rcx,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%rcx,8)
    incq    %rcx
    decq    %rdx
    jnz     .Lscalar_loop

.Lrow_next:
    addq    %r11, %r9               /* advance to next row            */
    addq    %r11, %r10
    incq    %r8
    jmp     .Lrow

.Lsweep_ret:
    ret

    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align  8
.Lc02:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
