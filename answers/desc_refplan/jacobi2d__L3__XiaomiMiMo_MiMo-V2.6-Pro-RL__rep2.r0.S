/*
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * System V: rdi = tsteps, rsi = n, rdx = A, rcx = B.
 *
 * Each tstep consists of two half-steps (A -> B, B -> A).  We run
 * 2*tsteps half-steps, keeping the source in rdx and the destination in
 * rcx and swapping them after every half-step.
 *
 * For a half-step, interior element (i,j) of the destination is set to
 *   0.2 * (src[i][j] + src[i][j-1] + src[i][j+1] + src[i-1][j] + src[i+1][j])
 * for 1 <= i,j <= n-2.  Borders are never written.
 */

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        pushq   %rbx
        pushq   %r12

        vbroadcastsd .LC0(%rip), %ymm15         /* ymm15 = 0.2 (all lanes) */

        leaq    (%rdi,%rdi), %rdi               /* rdi = 2*tsteps half-steps */

.Lstep_loop:
        testq   %rdi, %rdi
        jle     .Ldone

        /* Row pointers: src row i-1, src row i, src row i+1, dst row i.
           Initially i = 1.  All four advance by 8*n per row. */
        movq    %rdx, %rbx                      /* src row i-1 */
        leaq    (%rdx,%rsi,8), %r10             /* src row i   */
        leaq    (%r10,%rsi,8), %r12             /* src row i+1 */
        leaq    (%rcx,%rsi,8), %r11             /* dst row i   */
        movq    $1, %r8                         /* i = 1 */
        leaq    -1(%rsi), %rax                  /* rax = n-1 (row limit) */

.Lrow_loop:
        cmpq    %rax, %r8                       /* while i < n-1 */
        jge     .Lrow_done

        /* rax = 1 + ((n-2) & -4): end (exclusive) of the vectorized columns */
        leaq    -2(%rsi), %rax
        andq    $-4, %rax
        addq    $1, %rax

        movq    $1, %r9                         /* j = 1 */

        /* Vector part: 4 interior columns at a time. */
.Lvec_loop:
        cmpq    %rax, %r9
        jge     .Lvec_done

        vmovupd (%r10,%r9,8), %ymm0             /* centre  src[i][j   .. j+3] */
        vmovupd -8(%r10,%r9,8), %ymm1           /* left    src[i][j-1 .. j+2] */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd 8(%r10,%r9,8), %ymm2            /* right   src[i][j+1 .. j+4] */
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd (%rbx,%r9,8), %ymm1             /* up      src[i-1][j .. j+3] */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd (%r12,%r9,8), %ymm2             /* down    src[i+1][j .. j+3] */
        vaddpd  %ymm2, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%r9,8)             /* dst[i][j .. j+3] */

        addq    $4, %r9
        jmp     .Lvec_loop

.Lvec_done:
        /* Scalar tail: same formula for the remaining interior columns,
           j = rax .. n-2. */
        leaq    -1(%rsi), %rax                  /* rax = n-1 */
.Lsca_loop:
        cmpq    %rax, %r9                       /* while j < n-1 */
        jge     .Lsca_done

        vmovsd  (%r10,%r9,8), %xmm0
        vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0
        vaddsd  8(%r10,%r9,8), %xmm0, %xmm0
        vaddsd  (%rbx,%r9,8), %xmm0, %xmm0
        vaddsd  (%r12,%r9,8), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11,%r9,8)

        addq    $1, %r9
        jmp     .Lsca_loop

.Lsca_done:
        /* Next row: advance all four row pointers by 8*n. */
        leaq    (%rbx,%rsi,8), %rbx
        leaq    (%r10,%rsi,8), %r10
        leaq    (%r12,%rsi,8), %r12
        leaq    (%r11,%rsi,8), %r11
        addq    $1, %r8
        cmpq    %rax, %r8                       /* rax still holds n-1 */
        jl      .Lrow_loop

.Lrow_done:
        /* Swap source and destination for the next half-step. */
        xchg    %rdx, %rcx
        decq    %rdi
        jmp     .Lstep_loop

.Ldone:
        vzeroupper
        popq    %r12
        popq    %rbx
        ret
        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .align  8
.LC0:
        .double 0.2

        .section .note.GNU-stack,"",@progbits
