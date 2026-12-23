/*
 * void jacobi2d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64 ABI:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Two sweeps are performed per time step (A -> B, then B -> A).  Both sweeps
 * are exactly the same computation, so they are implemented once and executed
 * 2*tsteps times with the source/destination pointers exchanged after each one.
 *
 * Interior element (i,j) is computed as
 *      d[j] = 0.2 * (s[j] + s[j-1] + s[j+1] + sdown[j] + sup[j])
 * which per-lane matches the C evaluation order (center, left, right, i+1, i-1).
 *
 * 4 doubles are processed per inner iteration with AVX; the remaining 1..3
 * columns are handled with scalar SSE2/AVX code.  Only indices 1 .. n-2 are
 * ever stored, so borders of both matrices are left untouched.  All loads stay
 * inside the matrix (rows 0..n-1, columns 0..n-1).
 *
 * No function calls are made; ymm/xmm registers are caller saved in the ABI.
 */

        .text
        .p2align 4
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        testq   %rdi, %rdi
        jle     .Lreturn
        cmpq    $3, %rsi
        jl      .Lreturn

        movq    %rdi, %r15
        addq    %r15, %r15              /* r15 = 2*tsteps sweeps           */
        movq    %rsi, %r14              /* r14 = n                         */
        movq    %rdx, %r12              /* r12 = current source matrix     */
        movq    %rcx, %r13              /* r13 = current destination matrix*/
        movq    %rsi, %rbx
        salq    $3, %rbx                /* rbx = row stride in bytes = 8*n */

        vbroadcastsd .LC0(%rip), %ymm5  /* 0.2 in every lane               */

        .p2align 4
.Lsweep:
        /* row pointers for the first row i = 1 */
        movq    %r12, %r8               /* source row i-1                  */
        leaq    (%r12,%rbx), %r9        /* source row i                    */
        leaq    (%r9,%rbx), %r10        /* source row i+1                  */
        leaq    (%r13,%rbx), %r11       /* destination row i               */

        leaq    -2(%r14), %rax          /* rows:   i = 1 .. n-2            */
        leaq    -2(%r14), %rdx          /* columns: 1 .. n-2  (n-2 items)  */
        andq    $-4, %rdx               /* items handled with vectors      */
        incq    %rdx                    /* rdx = first scalar j (= 1 + K)  */
        movq    %rdx, %rsi              /* rsi = scalar start              */
        leaq    -1(%r14), %rdi          /* rdi = exclusive end (n-1)       */

        .p2align 4
.Lrow:
        movq    $1, %rcx                /* j = 1                           */
        cmpq    %rdx, %rcx
        jae     .Lscalar

        .p2align 4
.Lvector:
        vmovupd (%r9,%rcx,8), %ymm0             /* s[j..j+3]   (center)    */
        vaddpd  -8(%r9,%rcx,8), %ymm0, %ymm0    /* + s[j-1..j+2] (left)    */
        vaddpd   8(%r9,%rcx,8), %ymm0, %ymm0    /* + s[j+1..j+4] (right)   */
        vaddpd  (%r10,%rcx,8), %ymm0, %ymm0     /* + sdown                  */
        vaddpd  (%r8,%rcx,8), %ymm0, %ymm0      /* + sup                    */
        vmulpd  %ymm5, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%rcx,8)
        addq    $4, %rcx
        cmpq    %rdx, %rcx
        jb      .Lvector

        .p2align 4
.Lscalar:
        movq    %rsi, %rcx
        .p2align 4
.Lscalar_loop:
        cmpq    %rdi, %rcx
        jae     .Lrow_next
        vmovsd  (%r9,%rcx,8), %xmm0             /* center                  */
        vaddsd  -8(%r9,%rcx,8), %xmm0, %xmm0    /* left                    */
        vaddsd   8(%r9,%rcx,8), %xmm0, %xmm0    /* right                   */
        vaddsd  (%r10,%rcx,8), %xmm0, %xmm0     /* i+1                     */
        vaddsd  (%r8,%rcx,8), %xmm0, %xmm0      /* i-1                     */
        vmulsd  %xmm5, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11,%rcx,8)
        incq    %rcx
        jmp     .Lscalar_loop

.Lrow_next:
        addq    %rbx, %r8
        addq    %rbx, %r9
        addq    %rbx, %r10
        addq    %rbx, %r11
        decq    %rax
        jnz     .Lrow

        xchgq   %r12, %r13              /* swap source and destination     */
        decq    %r15
        jnz     .Lsweep

.Lreturn:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .align  8
.LC0:
        .double 0.2

        .section .note.GNU-stack,"",@progbits
