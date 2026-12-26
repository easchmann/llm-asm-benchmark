/*
 * void jacobi2d(long tsteps, long n, double *A, double *B);
 *
 * System V ABI: rdi = tsteps, rsi = n, rdx = A, rcx = B.
 * The two alternating update loops are executed as 2*tsteps half-steps,
 * each of which transforms src -> dst; src/dst are swapped after every
 * half-step (rdx = src, rcx = dst).
 */

        .text
        .globl jacobi2d
        .type jacobi2d, @function
        .align 16
jacobi2d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13

        leaq    (%rdi,%rdi), %rdi           /* rdi = 2 * tsteps half-steps */

        leaq    -1(%rsi), %r13              /* r13 = n - 1  (first index past interior) */
        leaq    -2(%rsi), %rax              /* interior columns count = n - 2 */
        andq    $-4, %rax
        incq    %rax                        /* rax = 1 + ((n-2) & -4): end of vector part */

        vbroadcastsd .LC0(%rip), %ymm15     /* ymm15 = {0.2,0.2,0.2,0.2} */

.Lhalf:
        testq   %rdi, %rdi
        jz      .Ldone

        /* Row pointers for i = 1: rows i-1, i, i+1 of src and row i of dst. */
        movq    %rdx, %rbx                  /* rbx = src row i-1 */
        leaq    (%rdx,%rsi,8), %r10         /* r10 = src row i   */
        leaq    (%r10,%rsi,8), %r12         /* r12 = src row i+1 */
        leaq    (%rcx,%rsi,8), %r11         /* r11 = dst row i   */
        movq    $1, %r8                     /* i = 1 */

.Lrow:
        cmpq    %r13, %r8                   /* i < n-1 ? */
        jge     .Lhalf_next

        movq    $1, %r9                     /* j = 1 */
.Lvec:
        cmpq    %rax, %r9                   /* j < 1+((n-2)&-4) ? */
        jge     .Lscalar

        vmovupd (%r10,%r9,8), %ymm0                 /* centre  (i , j..j+3)     */
        vaddpd  -8(%r10,%r9,8), %ymm0, %ymm0        /* left     (i , j-1..j+2)  */
        vaddpd  8(%r10,%r9,8), %ymm0, %ymm0         /* right    (i , j+1..j+4)  */
        vaddpd  (%r12,%r9,8), %ymm0, %ymm0          /* (i+1 , j..j+3)           */
        vaddpd  (%rbx,%r9,8), %ymm0, %ymm0          /* (i-1 , j..j+3)           */
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%r9,8)
        addq    $4, %r9
        jmp     .Lvec

.Lscalar:
        cmpq    %r13, %r9                   /* j < n-1 ? */
        jge     .Lrow_next

        vmovsd  (%r10,%r9,8), %xmm0
        vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0
        vaddsd  8(%r10,%r9,8), %xmm0, %xmm0
        vaddsd  (%r12,%r9,8), %xmm0, %xmm0
        vaddsd  (%rbx,%r9,8), %xmm0, %xmm0
        vmulsd  .LC0(%rip), %xmm0, %xmm0
        vmovsd  %xmm0, (%r11,%r9,8)
        incq    %r9
        jmp     .Lscalar

.Lrow_next:
        leaq    (%rbx,%rsi,8), %rbx         /* next row i-1 */
        leaq    (%r10,%rsi,8), %r10         /* next row i   */
        leaq    (%r12,%rsi,8), %r12         /* next row i+1 */
        leaq    (%r11,%rsi,8), %r11         /* next dst row */
        incq    %r8
        jmp     .Lrow

.Lhalf_next:
        xchgq   %rdx, %rcx                  /* swap src and dst */
        decq    %rdi
        jnz     .Lhalf

.Ldone:
        vzeroupper
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size jacobi2d, .-jacobi2d

        .section .rodata
        .align 32
.LC0:
        .quad   0x3FC999999999999A          /* 0.2 */
        .quad   0x3FC999999999999A
        .quad   0x3FC999999999999A
        .quad   0x3FC999999999999A
