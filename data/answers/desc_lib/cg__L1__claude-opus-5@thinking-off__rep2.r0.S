/* =====================================================================
 *  double cg(long nx, long ny, long nz, long iters,
 *            const double *b, double *x, double *work)
 *
 *  Conjugate gradient for the 7-point 3-D Laplacian stencil.
 *
 *  System V AMD64 arguments:
 *      rdi = nx   rsi = ny   rdx = nz   rcx = iters
 *      r8  = b    r9  = x    16(%rbp) = work
 *
 *  With n = nx*ny*nz the scratch array is split into
 *      r = work,   p = work + n,   q = work + 2*n
 *
 *  Only SSE2 / AVX / AVX2 instructions are used.  The do_* labels are
 *  internal helpers that belong to this code; no external function is
 *  called.
 * ===================================================================== */

/* ---- rbp-relative frame slots -------------------------------------- */
        .set    F_NX,    -48
        .set    F_NY,    -56
        .set    F_NZ,    -64
        .set    F_ITERS, -72
        .set    F_B,     -80
        .set    F_X,     -88
        .set    F_R,     -96
        .set    F_P,    -104
        .set    F_Q,    -112
        .set    F_N,    -120
        .set    F_NYZ,  -128
        .set    F_I,    -136
        .set    F_J,    -144
        .set    F_RR,   -152
        .set    F_ALPHA,-160
        .set    F_BETA, -168
        .set    F_TMP,  -176

        .section .rodata
        .align  32
.LC6:   .double 6.0
.LCm1:  .double -1.0
        .align  16
.LCsgn: .quad   0x8000000000000000
        .quad   0x8000000000000000

        .text
        .globl  cg
        .type   cg, @function
cg:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $216, %rsp

        movq    %rdi, F_NX(%rbp)
        movq    %rsi, F_NY(%rbp)
        movq    %rdx, F_NZ(%rbp)
        movq    %rcx, F_ITERS(%rbp)
        movq    %r8,  F_B(%rbp)
        movq    %r9,  F_X(%rbp)

        movq    %rsi, %rax
        imulq   %rdx, %rax
        movq    %rax, F_NYZ(%rbp)       /* ny*nz */
        imulq   %rdi, %rax
        movq    %rax, F_N(%rbp)         /* n */

        movq    16(%rbp), %rbx          /* work */
        movq    %rbx, F_R(%rbp)
        leaq    (%rbx,%rax,8), %rcx
        movq    %rcx, F_P(%rbp)
        leaq    (%rcx,%rax,8), %rcx
        movq    %rcx, F_Q(%rbp)

/* r = A(x) ; r = b - r */
        movq    F_X(%rbp), %r14
        movq    F_R(%rbp), %r15
        call    do_A
        vbroadcastsd .LCm1(%rip), %ymm8
        movq    F_R(%rbp), %r10
        movq    F_B(%rbp), %r11
        movq    F_N(%rbp), %r12
        call    do_xpby

/* p = r */
        movq    F_P(%rbp), %r10
        movq    F_R(%rbp), %r11
        movq    F_N(%rbp), %r12
        call    do_copy

/* rr = r.r */
        movq    F_R(%rbp), %r10
        movq    %r10, %r11
        movq    F_N(%rbp), %r12
        call    do_dot
        vmovsd  %xmm0, F_RR(%rbp)

.Lit:   cmpq    $0, F_ITERS(%rbp)
        jle     .Lret

        movq    F_P(%rbp), %r14
        movq    F_Q(%rbp), %r15
        call    do_A

        movq    F_P(%rbp), %r10
        movq    F_Q(%rbp), %r11
        movq    F_N(%rbp), %r12
        call    do_dot

        vmovsd  F_RR(%rbp), %xmm1
        vdivsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, F_ALPHA(%rbp)

        vbroadcastsd F_ALPHA(%rbp), %ymm8
        movq    F_X(%rbp), %r10
        movq    F_P(%rbp), %r11
        movq    F_N(%rbp), %r12
        call    do_axpy

        vmovsd  F_ALPHA(%rbp), %xmm0
        vxorpd  .LCsgn(%rip), %xmm0, %xmm0
        vmovsd  %xmm0, F_TMP(%rbp)
        vbroadcastsd F_TMP(%rbp), %ymm8
        movq    F_R(%rbp), %r10
        movq    F_Q(%rbp), %r11
        movq    F_N(%rbp), %r12
        call    do_axpy

        movq    F_R(%rbp), %r10
        movq    %r10, %r11
        movq    F_N(%rbp), %r12
        call    do_dot

        vdivsd  F_RR(%rbp), %xmm0, %xmm1
        vmovsd  %xmm0, F_RR(%rbp)
        vmovsd  %xmm1, F_BETA(%rbp)

        vbroadcastsd F_BETA(%rbp), %ymm8
        movq    F_P(%rbp), %r10
        movq    F_R(%rbp), %r11
        movq    F_N(%rbp), %r12
        call    do_xpby

        decq    F_ITERS(%rbp)
        jmp     .Lit

.Lret:  vmovsd  F_RR(%rbp), %xmm0
        vzeroupper
        addq    $216, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   cg, .-cg
