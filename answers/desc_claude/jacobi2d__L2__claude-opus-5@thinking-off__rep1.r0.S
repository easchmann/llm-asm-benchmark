/* jacobi2d: 5-point Jacobi stencil, AVX implementation
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 */

        .section .rodata
        .align 8
.Lconst02:
        .double 0.2

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function

/* ------------------------------------------------------------------
 * Macro: one sweep  dst[i][j] = 0.2*(src[i][j] + src[i][j-1]
 *                               + src[i][j+1] + src[i+1][j] + src[i-1][j])
 * for 1 <= i,j <= n-2.
 *
 * Inputs (preserved):
 *   r13 = src base pointer
 *   r14 = dst base pointer
 *   r8  = n
 *   r9  = n*8          (row stride in bytes)
 *   r10 = n-2          (interior count per row)
 *   r11 = (n-2) & ~3   (vectorized element count per row)
 *   ymm15 = {0.2,0.2,0.2,0.2}
 * Clobbers: rax, rbx, rsi, rdi, rbp, r15, r12, ymm0, ymm1
 * ------------------------------------------------------------------ */
        .macro  SWEEP
        mov     $1, %rbx                        /* i = 1 */
.Lrow\@:
        mov     %rbx, %rax
        imul    %r9, %rax                       /* i * n * 8 */
        lea     (%r13,%rax), %rsi               /* &src[i][0]   */
        lea     (%r14,%rax), %rdi               /* &dst[i][0]   */
        mov     %rsi, %rbp
        sub     %r9, %rbp                       /* &src[i-1][0] */
        lea     (%rsi,%r9), %r12                /* &src[i+1][0] */

        xor     %r15, %r15                      /* k = 0, j = k+1 */

        test    %r11, %r11
        jz      .Ltail\@

        .align  16
.Lvec\@:
        vmovupd 8(%rsi,%r15,8), %ymm0           /* src[i][j]    */
        vmovupd 16(%rsi,%r15,8), %ymm1          /* src[i][j+1]  */
        vaddpd  (%rsi,%r15,8), %ymm0, %ymm0     /* + src[i][j-1]*/
        vaddpd  8(%rbp,%r15,8), %ymm1, %ymm1    /* + src[i-1][j]*/
        vaddpd  8(%r12,%r15,8), %ymm0, %ymm0    /* + src[i+1][j]*/
        vaddpd  %ymm1, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, 8(%rdi,%r15,8)
        add     $4, %r15
        cmp     %r11, %r15
        jb      .Lvec\@

.Ltail\@:
        cmp     %r10, %r15
        jae     .Lrowend\@
.Ltailloop\@:
        vmovsd  8(%rsi,%r15,8), %xmm0
        vaddsd  (%rsi,%r15,8), %xmm0, %xmm0
        vaddsd  16(%rsi,%r15,8), %xmm0, %xmm0
        vaddsd  8(%rbp,%r15,8), %xmm0, %xmm0
        vaddsd  8(%r12,%r15,8), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, 8(%rdi,%r15,8)
        inc     %r15
        cmp     %r10, %r15
        jb      .Ltailloop\@

.Lrowend\@:
        inc     %rbx
        lea     -1(%r8), %rax                   /* n-1 */
        cmp     %rax, %rbx
        jb      .Lrow\@
        .endm

/* ------------------------------------------------------------------ */
jacobi2d:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $32, %rsp

        test    %rdi, %rdi
        jle     .Ldone
        cmp     $3, %rsi
        jl      .Ldone

        mov     %rdx, 0(%rsp)                   /* A base   */
        mov     %rcx, 8(%rsp)                   /* B base   */
        mov     %rdi, 16(%rsp)                  /* tsteps   */

        vbroadcastsd .Lconst02(%rip), %ymm15

        mov     %rsi, %r8                       /* n        */
        mov     %rsi, %r9
        shl     $3, %r9                         /* n*8      */
        lea     -2(%rsi), %r10                  /* n-2      */
        mov     %r10, %r11
        and     $-4, %r11                       /* nvec     */

.Ltime_loop:
        /* phase 1: B = stencil(A) */
        mov     0(%rsp), %r13                   /* src = A  */
        mov     8(%rsp), %r14                   /* dst = B  */
        SWEEP

        /* phase 2: A = stencil(B) */
        mov     8(%rsp), %r13                   /* src = B  */
        mov     0(%rsp), %r14                   /* dst = A  */
        SWEEP

        decq    16(%rsp)
        jnz     .Ltime_loop

.Ldone:
        vzeroupper
        add     $32, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   jacobi2d, .-jacobi2d
        .section .note.GNU-stack,"",@progbits
