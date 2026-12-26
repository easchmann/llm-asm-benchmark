/*
 * jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * x86-64, System V AMD64 calling convention, GNU assembler (AT&T syntax).
 * 256-bit AVX vectorisation of the interior stencil with an SSE2 scalar tail.
 *
 * Register map used inside the kernel:
 *   %rdi  = tsteps (clock)
 *   %rdx  = A base, %rcx = B base
 *   %rbx  = +8*n   (row stride in bytes)
 *   %r8   = -8*n   (negative row stride, selects the row above)
 *   %r12  = n-2    (number of interior rows)
 *   %r13  = (n-2)/4   (full 4-wide vector iterations per row)
 *   %r14  = (n-2)%4   (leftover (scalar) columns per row)
 *   %ymm5 = 0.2 x4    %xmm6 = 0.2
 */

        .text

/* ------------------------------------------------------------------
 * SWEEP src, dst
 *
 *   One full pass: rows i = 1 .. n-2, columns j = 1 .. n-2
 *   dst[i*n+j] = 0.2*( src[i*n+j]   + src[i*n+j-1] + src[i*n+j+1]
 *                    + src[(i+1)*n+j] + src[(i-1)*n+j] )
 *
 * The additions are performed in exactly the order of the reference
 * code ((c + left) + right) + down) + up) and the scaling is a single
 * multiplication, so results are bit-identical to the C version.
 *
 * All loads stay inside the matrices: for a 4-wide block starting at
 * column j the widest column touched is j+4, and 4*floor((n-2)/4)+1
 * <= n-1; in the scalar tail the widest column touched is j+1 <= n-1.
 *
 * Clobbers: %rax %rsi %r9 %r10 %r11 %r15, xmm/ymm 0..4
 * ------------------------------------------------------------------ */
        .macro  SWEEP SRC, DST

        leaq    (\SRC,%rbx,1), %r15      /* %src row 1 (column 0) */
        leaq    (\DST,%rbx,1), %r10      /* %dst row 1 (column 0) */
        movq    %r12, %rax               /* interior rows to do */

        .p2align 4
1:      /* ---------------- row i ---------------- */
        leaq    8(%r15), %rsi            /* pSrc = &src[i][1]    */
        leaq    8(%r10), %r9             /* pDst = &dst[i][1]    */

        movq    %r13, %r11
        testq   %r11, %r11
        jz      3f

        .p2align 4
2:      /* -------- 4 columns per iteration -------- */
        vmovupd     (%rsi), %ymm0                /* center            */
        vmovupd     -8(%rsi), %ymm1              /* j-1               */
        vmovupd     8(%rsi), %ymm2               /* j+1               */
        vmovupd     (%rsi,%rbx,1), %ymm3         /* row i+1           */
        vmovupd     (%rsi,%r8,1), %ymm4          /* row i-1           */
        vaddpd      %ymm1, %ymm0, %ymm0          /* c + left          */
        vaddpd      %ymm2, %ymm0, %ymm0          /*   + right         */
        vaddpd      %ymm3, %ymm0, %ymm0          /*   + below         */
        vaddpd      %ymm4, %ymm0, %ymm0          /*   + above         */
        vmulpd      %ymm5, %ymm0, %ymm0          /*   * 0.2           */
        vmovupd     %ymm0, (%r9)
        addq        $32, %rsi
        addq        $32, %r9
        decq        %r11
        jnz         2b

3:      /* -------- scalar tail (1..3 columns) -------- */
        movq        %r14, %r11
        testq       %r11, %r11
        jz          5f

        .p2align 4
4:
        movsd       (%rsi), %xmm0
        addsd       -8(%rsi), %xmm0
        addsd       8(%rsi), %xmm0
        addsd       (%rsi,%rbx,1), %xmm0
        addsd       (%rsi,%r8,1), %xmm0
        mulsd       %xmm6, %xmm0
        movsd       %xmm0, (%r9)
        addq        $8, %rsi
        addq        $8, %r9
        decq        %r11
        jnz         4b

5:      /* -------- next row -------- */
        addq        %rbx, %r15
        addq        %rbx, %r10
        decq        %rax
        jnz         1b

        .endm

/* ------------------------------------------------------------------ */
        .globl  jacobi2d
        .type   jacobi2d, @function
        .p2align 5
jacobi2d:
        /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        testq   %rdi, %rdi
        jle     .Lreturn
        cmpq    $3, %rsi
        jl      .Lreturn

        leaq    (,%rsi,8), %rbx          /* %rbx = 8*n  */
        movq    %rbx, %r8
        negq    %r8                      /* %r8  = -8*n */

        leaq    -2(%rsi), %r12           /* interior rows      */
        movq    %r12, %r13
        shrq    $2, %r13                 /* vectors per row    */
        movq    %r12, %r14
        andq    $3, %r14                 /* tail columns/row   */

        vmovupd .LC0x4(%rip), %ymm5      /* 0.2 0.2 0.2 0.2    */
        vmovsd  .LC0x4(%rip), %xmm6      /* 0.2                */

        .p2align 4
.Lstep:
        SWEEP   %rdx, %rcx               /* A -> B  (first pass)  */
        SWEEP   %rcx, %rdx               /* B -> A  (second pass) */
        decq    %rdi
        jnz     .Lstep

        vzeroupper
.Lreturn:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .p2align 5
.LC0x4:
        .double 0.2
        .double 0.2
        .double 0.2
        .double 0.2

        .section .note.GNU-stack,"",@progbits
