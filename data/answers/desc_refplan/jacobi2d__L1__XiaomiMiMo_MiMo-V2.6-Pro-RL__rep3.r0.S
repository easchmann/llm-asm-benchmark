/*
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * row-major n x n matrices, A/B in rdi.. no: tsteps=rdi, n=rsi, A=rdx, B=rcx.
 *
 * Registers used:
 *   rdi  number of half-steps left (2 * tsteps)
 *   rsi  n
 *   rdx  source matrix of the current half-step      (swapped with rcx)
 *   rcx  destination matrix of the current half-step (swapped with rdx)
 *   r8   row index i                r9   column index j
 *   r10  source row i               r11  destination row i
 *   rbx  source row i-1             r12  source row i+1
 *   rax  row stride 8*n bytes       r14  n-1 (exclusive bounds of i and j)
 *   r13  end of vector part = 1 + ((n-2) & -4)
 *   ymm15 0.2 broadcast
 */

        .text
        .globl jacobi2d
        .type jacobi2d, @function
        .p2align 4,,15
jacobi2d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        /* two half-steps per time step */
        addq    %rdi, %rdi

        /* ymm15 = 0.2 in all four lanes */
        vbroadcastsd .LC0(%rip), %ymm15

        .p2align 4
.Lhalfstep:
        /* r14 = n - 1 : exclusive bound for i and j */
        leaq    -1(%rsi), %r14
        /* r13 = 1 + ((n - 2) & -4) : first j past the vector part */
        movq    %rsi, %r13
        subq    $2, %r13
        andq    $-4, %r13
        addq    $1, %r13
        /* rax = 8 * n : row stride in bytes */
        leaq    (,%rsi,8), %rax

        /* row pointers, starting at row 1 */
        movq    %rdx, %rbx
        leaq    (%rdx,%rax), %r10
        leaq    (%rdx,%rax,2), %r12
        leaq    (%rcx,%rax), %r11
        movq    $1, %r8

        .p2align 4
.Lrow:
        cmpq    %r14, %r8
        jae     .Lhalfstep_done
        movq    $1, %r9
        cmpq    %r13, %r9
        jae     .Lscalar

        .p2align 4
.Lvector:
        vmovupd (%r10,%r9,8),    %ymm0        /* row i,   col j   (centre) */
        vmovupd -8(%r10,%r9,8),  %ymm1        /* row i,   col j-1 (left)   */
        vmovupd 8(%r10,%r9,8),   %ymm2        /* row i,   col j+1 (right)  */
        vmovupd (%r12,%r9,8),    %ymm3        /* row i+1, col j            */
        vmovupd (%rbx,%r9,8),    %ymm4        /* row i-1, col j            */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%r9,8)
        addq    $4, %r9
        cmpq    %r13, %r9
        jb      .Lvector

        .p2align 4
.Lscalar:
        cmpq    %r14, %r9
        jae     .Lrow_done
        vmovsd  (%r10,%r9,8),    %xmm0
        vaddsd  -8(%r10,%r9,8),  %xmm0, %xmm0
        vaddsd  8(%r10,%r9,8),   %xmm0, %xmm0
        vmovsd  (%r12,%r9,8),    %xmm1
        vmovsd  (%rbx,%r9,8),    %xmm2
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11,%r9,8)
        addq    $1, %r9
        jmp     .Lscalar

.Lrow_done:
        addq    %rax, %r10
        addq    %rax, %rbx
        addq    %rax, %r12
        addq    %rax, %r11
        addq    $1, %r8
        jmp     .Lrow

.Lhalfstep_done:
        /* source and destination trade places */
        xchgq   %rdx, %rcx
        decq    %rdi
        jnz     .Lhalfstep

        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .align 8
.LC0:
        .double 0.2
