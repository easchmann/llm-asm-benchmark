/*
 * jacobi2d(tsteps, n, A, B) - 5-point Jacobi stencil, x86-64 Linux, SysV ABI.
 *
 * One Jacobi step = two half-sweeps:
 *   B_{i,j} = 0.2*(A_{i,j} + A_{i,j-1} + A_{i,j+1} + A_{i+1,j} + A_{i-1,j})
 *   A_{i,j} = 0.2*(B_{i,j} + B_{i,j-1} + B_{i,j+1} + B_{i+1,j} + B_{i-1,j})
 * for 1 <= i,j <= n-2.  Each half-sweep reads only one array and writes only
 * the other (the arrays are disjoint), so it is implemented as one generic
 * sweep "dst = 0.2 * five-point-stencil(src)" run 2*tsteps times with the two
 * matrix roles exchanged after every sweep.
 */

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* empty interior or no steps -> nothing to do */
        cmpq    $3, %rsi
        jl      .Ldone
        testq   %rdi, %rdi
        jle     .Ldone

        leaq    -2(%rsi), %r13          /* r13 = n-2 (interior size) */
        movq    %r13, %r15
        shrq    $2, %r15                /* r15 = (n-2)>>2  full 4-double chunks */
        leaq    (%rdi,%rdi), %r14       /* r14 = 2*tsteps sweeps */

        vbroadcastsd .LC0(%rip), %ymm15 /* all lanes = 0.2 */

/*
 * Sweep loop:   %rdx = source base (S),  %rcx = destination base (D).
 * Row pointers all point at the same column:
 *   %r10 = p_up    (row i-1)
 *   %r9  = p_cur   (row i)
 *   %r11 = p_down  (row i+1)
 *   %r8  = p_dst   (row i of dst)
 * They start at column 1 and are advanced in lock-step by +32 (vector) or
 * +8 (scalar) per processed column and by +16 at the end of every row.
 */
.Lsweep:
        leaq    8(%rdx), %r10           /* S + 8        : row 0, column 1 */
        leaq    (%r10,%rsi,8), %r9      /* S + 8        + 8*n : row 1, column 1 */
        leaq    (%r9,%rsi,8), %r11      /* S + 8        + 16*n: row 2, column 1 */
        leaq    8(%rcx,%rsi,8), %r8     /* D + 8*n + 8        : row 1, column 1 */
        movq    %r13, %r12              /* rows_left = n-2 */

.Lrow:
        movq    %r15, %rax
        testq   %rax, %rax
        je      .Ltail

/* vector loop: 4 columns (j .. j+3), j+3 <= n-2 */
.Lvec:
        vmovupd (%r9), %ymm0            /* centre  j   .. j+3 */
        vmovupd -8(%r9), %ymm1          /* left    j-1 .. j+2 */
        vmovupd 8(%r9), %ymm2           /* right   j+1 .. j+4 (<= n-1) */
        vaddpd  %ymm1, %ymm0, %ymm0     /* ((c + l) + r) ... */
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd (%r11), %ymm3           /* down (i+1,j) */
        vaddpd  %ymm3, %ymm0, %ymm0
        vmovupd (%r10), %ymm4           /* up (i-1,j) */
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0    /* * 0.2 */
        vmovupd %ymm0, (%r8)
        addq    $32, %r10
        addq    $32, %r11
        addq    $32, %r9
        addq    $32, %r8
        decq    %rax
        jne     .Lvec

/* scalar tail: (n-2) & 3 remaining columns */
.Ltail:
        movq    %r13, %rdi
        andq    $3, %rdi
        je      .Lnextrow
.Lscal:
        vmovsd  (%r9), %xmm0
        vaddsd  -8(%r9), %xmm0, %xmm0
        vaddsd  8(%r9), %xmm0, %xmm0
        vaddsd  (%r11), %xmm0, %xmm0
        vaddsd  (%r10), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r8)
        addq    $8, %r10
        addq    $8, %r11
        addq    $8, %r9
        addq    $8, %r8
        decq    %rdi
        jne     .Lscal

/* from column n-1 of row i to column 1 of row i+1 is 2 elements = 16 bytes */
.Lnextrow:
        addq    $16, %r10
        addq    $16, %r11
        addq    $16, %r9
        addq    $16, %r8
        decq    %r12
        jne     .Lrow

        xchg    %rdx, %rcx              /* swap source and destination roles */
        decq    %r14
        jne     .Lsweep

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        ret
        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .align 8
.LC0:
        .quad   0x3FC999999999999A      /* double 0.2 */
        .section .note.GNU-stack,"",@progbits
