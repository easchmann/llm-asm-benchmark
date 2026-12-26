/* call-id: 744290 */
/* void jacobi2d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 */

        .section .rodata
        .align 8
.LC_point2:
        .double 0.2

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function

/* ---------------------------------------------------------------
 * PASS macro: one half-step,  dst[i][j] = 0.2*(s[i][j] + s[i][j-1]
 *                        + s[i][j+1] + s[i+1][j] + s[i-1][j])
 * Inputs:  %r8  = src base pointer
 *          %r9  = dst base pointer
 *          %rsi = n
 *          %r12 = n*8   (row stride in bytes)
 *          %r13 = n-2   (number of interior columns)
 *          %ymm0 = 0.2 broadcast
 * Clobbers: %rax, %rbx, %r10, %r11, %r14, %r15, %rdi, %ymm1
 * --------------------------------------------------------------- */
        .macro  PASS
        movq    $1, %rax                /* i = 1                  */
        leaq    (%r8,%r12), %r10        /* rowS = src + 1*n*8     */
        leaq    (%r9,%r12), %r11        /* rowD = dst + 1*n*8     */
        movq    %rsi, %r14
        decq    %r14                    /* limit = n-1            */
.Lrow\@:
        movq    $1, %rbx                /* j = 1                  */
        movq    %r13, %r15
        shrq    $2, %r15                /* number of 4-wide blocks*/
        testq   %r15, %r15
        jz      .Ltail\@

        .p2align 4
.Lvec\@:
        leaq    (%r10,%rbx,8), %rdi     /* &src[i][j]             */
        vmovupd (%rdi), %ymm1
        vaddpd  -8(%rdi), %ymm1, %ymm1
        vaddpd  8(%rdi), %ymm1, %ymm1
        vaddpd  (%rdi,%r12), %ymm1, %ymm1       /* row i+1        */
        subq    %r12, %rdi
        vaddpd  (%rdi), %ymm1, %ymm1            /* row i-1        */
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%r11,%rbx,8)
        addq    $4, %rbx
        decq    %r15
        jnz     .Lvec\@

.Ltail\@:
        cmpq    %r14, %rbx
        jge     .Lrowend\@
        .p2align 4
.Lsc\@:
        leaq    (%r10,%rbx,8), %rdi
        vmovsd  (%rdi), %xmm1
        vaddsd  -8(%rdi), %xmm1, %xmm1
        vaddsd  8(%rdi), %xmm1, %xmm1
        vaddsd  (%rdi,%r12), %xmm1, %xmm1
        subq    %r12, %rdi
        vaddsd  (%rdi), %xmm1, %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%r11,%rbx,8)
        incq    %rbx
        cmpq    %r14, %rbx
        jl      .Lsc\@

.Lrowend\@:
        addq    %r12, %r10
        addq    %r12, %r11
        incq    %rax
        cmpq    %r14, %rax
        jl      .Lrow\@
        .endm

/* --------------------------------------------------------------- */
jacobi2d:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        testq   %rdi, %rdi
        jle     .Ldone

        movq    %rdi, %rbp              /* tsteps counter         */

        movq    %rsi, %r12
        shlq    $3, %r12                /* n*8                    */
        movq    %rsi, %r13
        subq    $2, %r13                /* n-2                    */
        jle     .Ldone                  /* nothing to do (n < 3)  */

        vbroadcastsd .LC_point2(%rip), %ymm0

        .p2align 4
.Ltstep:
        /* ---- B = stencil(A) ---- */
        movq    %rdx, %r8               /* src = A                */
        movq    %rcx, %r9               /* dst = B                */
        PASS

        /* ---- A = stencil(B) ---- */
        movq    %rcx, %r8               /* src = B                */
        movq    %rdx, %r9               /* dst = A                */
        PASS

        decq    %rbp
        jnz     .Ltstep

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   jacobi2d, .-jacobi2d
        .section .note.GNU-stack,"",@progbits
