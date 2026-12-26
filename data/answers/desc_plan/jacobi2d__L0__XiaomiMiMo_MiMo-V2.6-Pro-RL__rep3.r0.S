/*
 * jacobi2d.S -- x86-64 (System V, Linux) implementation of
 *
 *   void jacobi2d(long tsteps, long n, double *A, double *B);
 *
 * A, B are n x n row-major double matrices.  Only interior elements
 * (1 <= i,j <= n-2) are written, the border of both arrays is preserved.
 *
 * One "sweep" =  stencil application src -> dst  over the interior.
 * The function performs 2*tsteps sweeps, alternating the roles of A and B
 * after every sweep, so sweep 0 computes B = f(A), sweep 1 computes A = f(B),
 * etc.  Exactly the same code runs for both sweeps.
 *
 * Per output element the executed arithmetic is
 *     ((((center + left) + right) + down) + up) * 0.2
 * using IEEE doubles and no FMA, i.e. bit-identical to the C reference.
 *
 * Inner loop: AVX 256-bit kernels (4 columns), unaligned accesses, with a
 * 1/2/3-element SSE scalar tail per interior row.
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

        /* ---- guards (contract: tsteps >= 1, n >= 3) ---- */
        testq   %rdi, %rdi
        jle     .Lexit
        cmpq    $3, %rsi
        jl      .Lexit

        /* ---- setup ---- */
        leaq    (%rdi,%rdi), %rbx       /* rbx = 2*tsteps sweeps          */
        movq    %rsi, %r14
        salq    $3, %r14                /* r14 = row stride 8*n bytes     */
        leaq    -2(%rsi), %r15          /* r15 = n-2                      */
        movq    %r15, %r11
        andq    $-4, %r11               /* r11 = nv = (n-2) & ~3          */
        leaq    -4(%r11), %r10          /* r10 = nv-4 (2x-unroll bound)   */
        movq    %rdx, %r12              /* r12 = src  (starts as A)       */
        movq    %rcx, %r13              /* r13 = dst  (starts as B)       */
        vbroadcastsd .L02(%rip), %ymm15 /* ymm15 = {0.2,0.2,0.2,0.2}      */

        /* ===================================================== */
        /*  sweep loop                                           */
        /* ===================================================== */
.Lsweep:
        movq    %r12, %rcx              /* rcx = row i-1                  */
        movq    %r12, %rax
        addq    %r14, %rax              /* rax = row i   (src)            */
        movq    %rax, %rdx
        addq    %r14, %rdx              /* rdx = row i+1 (src)            */
        movq    %r13, %rsi
        addq    %r14, %rsi              /* rsi = row i   (dst)            */
        movq    %r15, %r8               /* interior rows left = n-2       */

        /* ---- row loop: i = 1 .. n-2 ---- */
.Lrow:
        movl    $1, %edi                /* j = 1                          */

        /* ---- 2x-unrolled vector loop (8 columns per pass) ---- */
.Lv2:
        cmpq    %r10, %rdi              /* run while j < nv-4            */
        jge     .Lv1

        /* kernel at j  -> columns j .. j+3 */
        vmovupd (%rax,%rdi,8), %ymm0            /* center               */
        vmovupd -8(%rax,%rdi,8), %ymm1          /* left                 */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd 8(%rax,%rdi,8), %ymm1           /* right                */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd (%rdx,%rdi,8), %ymm1            /* row i+1              */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd (%rcx,%rdi,8), %ymm1            /* row i-1              */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%rsi,%rdi,8)

        /* kernel at j+4 -> columns j+4 .. j+7 */
        vmovupd 32(%rax,%rdi,8), %ymm2          /* center               */
        vmovupd 24(%rax,%rdi,8), %ymm3          /* left                 */
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd 40(%rax,%rdi,8), %ymm3          /* right                */
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd 32(%rdx,%rdi,8), %ymm3          /* row i+1              */
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd 32(%rcx,%rdi,8), %ymm3          /* row i-1              */
        vaddpd  %ymm3, %ymm2, %ymm2
        vmulpd  %ymm15, %ymm2, %ymm2
        vmovupd %ymm2, 32(%rsi,%rdi,8)

        addq    $8, %rdi
        jmp     .Lv2

        /* ---- remaining 4-wide vector kernels (j < nv) ---- */
.Lv1:
        cmpq    %r11, %rdi
        jge     .Lscalar

        vmovupd (%rax,%rdi,8), %ymm0            /* center j .. j+3      */
        vmovupd -8(%rax,%rdi,8), %ymm1          /* left   j-1 .. j+2    */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd 8(%rax,%rdi,8), %ymm1           /* right  j+1 .. j+4    */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd (%rdx,%rdi,8), %ymm1            /* row i+1              */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd (%rcx,%rdi,8), %ymm1            /* row i-1              */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%rsi,%rdi,8)

        addq    $4, %rdi
        jmp     .Lv1

        /* ---- scalar tail: (n-2) mod 4 columns ---- */
.Lscalar:
        cmpq    %r15, %rdi              /* while j <= n-2               */
        jg      .Lrow_next

        vmovsd  (%rax,%rdi,8), %xmm0            /* center               */
        vmovsd  -8(%rax,%rdi,8), %xmm1          /* left                 */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  8(%rax,%rdi,8), %xmm1           /* right                */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%rdx,%rdi,8), %xmm1            /* row i+1              */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%rcx,%rdi,8), %xmm1            /* row i-1              */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi,%rdi,8)

        addq    $1, %rdi
        jmp     .Lscalar

        /* ---- next interior row ---- */
.Lrow_next:
        addq    %r14, %rcx
        addq    %r14, %rax
        addq    %r14, %rdx
        addq    %r14, %rsi
        decq    %r8
        jnz     .Lrow

        /* ---- swap src <-> dst, next sweep ---- */
        movq    %r12, %r9
        movq    %r13, %r12
        movq    %r9,  %r13
        decq    %rbx
        jnz     .Lsweep

        /* ---- epilogue ---- */
.Lexit:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   jacobi2d, .-jacobi2d

/* exact double constant 0.2 (0x3FC999999999999A) */
        .section .rodata
        .p2align 3
.L02:
        .double 0.2
