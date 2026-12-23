/* jacobi2d(tsteps, n, A, B)
 *
 * rdi = tsteps, rsi = n, rdx = A, rcx = B   (System V)
 *
 * Deviations / refinements on the plan:
 *  - r8 holds the row-loop end pointer (source + 8*n*(n-1)) instead of the
 *    row index i.  This saves an extra limit register for the row loop; the
 *    row pointers are advanced by 8*n and compared against r8.
 *  - rax is reloaded per row: 1 + ((n-2) & -4) before the vector part,
 *    n-1 before the scalar part.
 * Everything else follows the plan.
 */

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        pushq   %rbx
        pushq   %r12

        testq   %rdi, %rdi
        jle     .Lexit
        addq    %rdi, %rdi                  /* two half-steps per time step */
        vbroadcastsd .Lc02(%rip), %ymm15    /* 0.2 in every lane */

.Lhalf:
        /* this half-step reads from *rdx and writes into *rcx */
        leaq    (%rdx,%rsi,8), %r10         /* source row i     = row 1 */
        movq    %rdx, %rbx                  /* source row i-1   = row 0 */
        leaq    (%r10,%rsi,8), %r12         /* source row i+1   = row 2 */
        leaq    (%rcx,%rsi,8), %r11         /* dest   row i     = row 1 */

        leaq    -1(%rsi), %rax              /* r8 = src + 8*n*(n-1) */
        imulq   %rsi, %rax
        leaq    (%rdx,%rax,8), %r8          /* first row past the interior */

.Lrow:
        cmpq    %r8, %r10
        jae     .Lswap                      /* all interior rows done */

        /* ---------- vector part: 4 columns per iteration ---------- */
        leaq    -2(%rsi), %rax
        andq    $-4, %rax
        incq    %rax                        /* rax = 1 + ((n-2) & -4) */
        movq    $1, %r9                     /* j = 1 */

.Lvec:
        cmpq    %rax, %r9
        jge     .Lscalar

        vmovupd  (%r10,%r9,8), %ymm0        /* centre (i,   j  .. j+3) */
        vmovupd  -8(%r10,%r9,8), %ymm1      /* left   (i,   j-1.. j+2) */
        vaddpd   %ymm1, %ymm0, %ymm0        /* centre + left           */
        vaddpd   8(%r10,%r9,8), %ymm0, %ymm0/* + right (i, j+1 .. j+4) */
        vaddpd   (%r12,%r9,8), %ymm0, %ymm0 /* + (i+1, j)              */
        vaddpd   (%rbx,%r9,8), %ymm0, %ymm0 /* + (i-1, j)              */
        vmulpd   %ymm15, %ymm0, %ymm0
        vmovupd  %ymm0, (%r11,%r9,8)

        addq    $4, %r9
        jmp     .Lvec

        /* ---------- scalar part: the remaining 0..3 columns ---------- */
.Lscalar:
        leaq    -1(%rsi), %rax              /* j < n-1 */
.Lsc:
        cmpq    %rax, %r9
        jge     .Lrowdone

        vmovsd   (%r10,%r9,8), %xmm0        /* centre */
        vaddsd   -8(%r10,%r9,8), %xmm0, %xmm0   /* + left  */
        vaddsd   8(%r10,%r9,8), %xmm0, %xmm0    /* + right */
        vaddsd   (%r12,%r9,8), %xmm0, %xmm0     /* + (i+1) */
        vaddsd   (%rbx,%r9,8), %xmm0, %xmm0     /* + (i-1) */
        vmulsd   %xmm15, %xmm0, %xmm0
        vmovsd   %xmm0, (%r11,%r9,8)

        incq    %r9
        jmp     .Lsc

.Lrowdone:
        leaq    (%r10,%rsi,8), %r10
        leaq    (%rbx,%rsi,8), %rbx
        leaq    (%r12,%rsi,8), %r12
        leaq    (%r11,%rsi,8), %r11
        jmp     .Lrow

.Lswap:
        movq    %rdx, %rax                  /* swap source and destination */
        movq    %rcx, %rdx
        movq    %rax, %rcx
        decq    %rdi
        jnz     .Lhalf

        vzeroupper

.Lexit:
        popq    %r12
        popq    %rbx
        ret

        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .p2align 5
.Lc02:
        .double 0.2

        .section .note.GNU-stack,"",@progbits
