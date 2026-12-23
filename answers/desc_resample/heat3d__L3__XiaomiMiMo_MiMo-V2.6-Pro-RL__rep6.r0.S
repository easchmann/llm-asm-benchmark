/*
 * heat3d()  --  x86-64 (SSE2/AVX/AVX2) implementation, GNU assembler (AT&T)
 *
 *   void heat3d(long tsteps, long n, double *A, double *B);
 *
 *   A and B are n x n x n arrays, element (i,j,k) lives at byte offset
 *   ((i*n + j)*n + k)*8, i.e. k is the fastest running index.
 *
 *   For every interior point (1 <= i,j,k <= n-2):
 *
 *      d_i = (A(i+1,j,k) - 2*A(i,j,k)) + A(i-1,j,k)
 *      d_j = (A(i,j+1,k) - 2*A(i,j,k)) + A(i,j-1,k)
 *      d_k = (A(i,j,k+1) - 2*A(i,j,k)) + A(i,j,k-1)
 *      B(i,j,k) = A(i,j,k) + 0.125*(d_i + d_j + d_k)
 *
 *   and then the same from B back into A.  This whole pair of sweeps is
 *   repeated tsteps times.  Boundary elements are never touched.
 *
 *   SysV AMD64: rdi=tsteps rsi=n rdx=A rcx=B
 *   Callee-saved registers rbx, rbp, r12..r15 are preserved.
 *   All vector registers are caller saved (and are freed with vzeroupper).
 */

        .text
        .globl  heat3d
        .type   heat3d, @function

/* --- 4-wide vector update of a k-run -----------------------------
 * in : %rsi = address of first centre, %rdx = address of first result
 *      %r12 = +jStep (8n), %r8 = -jStep
 *      %r13 = +iStep (8n^2), %r9 = -iStep
 *      %ymm14 = 0.125 broadcast
 * out: %rsi, %rdx advanced by 32 bytes
 * --------------------------------------------------------------- */
.macro VEC4
        vmovupd (%rsi),          %ymm0         /* A(i,j,k)   */
        vmovupd 8(%rsi),         %ymm1         /* A(i,j,k+1) */
        vmovupd -8(%rsi),        %ymm2         /* A(i,j,k-1) */
        vmovupd (%rsi,%r12),     %ymm3         /* A(i,j+1,k) */
        vmovupd (%rsi,%r8),      %ymm4         /* A(i,j-1,k) */
        vmovupd (%rsi,%r13),     %ymm5         /* A(i+1,j,k) */
        vmovupd (%rsi,%r9),      %ymm6         /* A(i-1,j,k) */

        vaddpd  %ymm0,   %ymm0,  %ymm7         /* 2*centre (exact) */
        vsubpd  %ymm7,   %ymm5,  %ymm5
        vaddpd  %ymm6,   %ymm5,  %ymm5         /* d_i */
        vsubpd  %ymm7,   %ymm3,  %ymm3
        vaddpd  %ymm4,   %ymm3,  %ymm3         /* d_j */
        vsubpd  %ymm7,   %ymm1,  %ymm1
        vaddpd  %ymm2,   %ymm1,  %ymm1         /* d_k */

        vaddpd  %ymm3,   %ymm5,  %ymm5         /* d_i + d_j */
        vaddpd  %ymm1,   %ymm5,  %ymm5         /* + d_k     */
        vmulpd  %ymm14,  %ymm5,  %ymm5         /* * 0.125   */
        vaddpd  %ymm5,   %ymm0,  %ymm0         /* + centre  */

        vmovupd %ymm0,   (%rdx)
        addq    $32,     %rsi
        addq    $32,     %rdx
.endm

/* --- scalar tail, identical arithmetic -------------------------- */
.macro SCALA
        vmovsd  (%rsi),          %xmm0
        vmovsd  8(%rsi),         %xmm1
        vmovsd  -8(%rsi),        %xmm2
        vmovsd  (%rsi,%r12),     %xmm3
        vmovsd  (%rsi,%r8),      %xmm4
        vmovsd  (%rsi,%r13),     %xmm5
        vmovsd  (%rsi,%r9),      %xmm6

        vaddsd  %xmm0,   %xmm0,  %xmm7
        vsubsd  %xmm7,   %xmm5,  %xmm5
        vaddsd  %xmm6,   %xmm5,  %xmm5
        vsubsd  %xmm7,   %xmm3,  %xmm3
        vaddsd  %xmm4,   %xmm3,  %xmm3
        vsubsd  %xmm7,   %xmm1,  %xmm1
        vaddsd  %xmm2,   %xmm1,  %xmm1

        vaddsd  %xmm3,   %xmm5,  %xmm5
        vaddsd  %xmm1,   %xmm5,  %xmm5
        vmulsd  %xmm14,  %xmm5,  %xmm5
        vaddsd  %xmm5,   %xmm0,  %xmm0

        vmovsd  %xmm0,   (%rdx)
        addq    $8,      %rsi
        addq    $8,      %rdx
.endm

/* --- one full 3-D sweep : dst <- f(src) -------------------------- */
.macro SWEEP src dst
        movq    %r14,    %rax
        subq    $2,      %rax              /* i iterations = n-2 */
        movq    %r13,    %r10
        addq    %r12,    %r10              /* byte offset of (1,1,0) */
.Li\@:
        movq    %r14,    %rdi
        subq    $2,      %rdi              /* j iterations = n-2 */
.Lj\@:
        leaq    8(%r10), %rsi              /* move to k = 1 */
        addq    \src,    %rsi
        leaq    8(%r10), %rdx
        addq    \dst,    %rdx

        movq    %r14,    %rcx
        subq    $2,      %rcx              /* k elements = n-2 */

        cmpq    $8,      %rcx
        jb      .Lv4\@
.Lv8\@:
        VEC4
        VEC4
        subq    $8,      %rcx
        cmpq    $8,      %rcx
        jae     .Lv8\@
.Lv4\@:
        cmpq    $4,      %rcx
        jb      .Lsc\@
        VEC4
        subq    $4,      %rcx
.Lsc\@:
        testq   %rcx,    %rcx
        jz      .Lje\@
.Lsl\@:
        SCALA
        decq    %rcx
        jnz     .Lsl\@
.Lje\@:
        addq    %r12,    %r10              /* next j row */
        decq    %rdi
        jnz     .Lj\@
        leaq    (%r10,%r12,2), %r10        /* next i plane (n*jStep - (n-2)*jStep) */
        decq    %rax
        jnz     .Li\@
.endm

        .p2align 4
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi,    %r15              /* tsteps */
        movq    %rsi,    %r14              /* n      */
        movq    %rdx,    %rbx              /* A      */
        movq    %rcx,    %rbp              /* B      */

        movq    %r14,    %r12
        shlq    $3,      %r12              /* jStep = 8n        */
        movq    %r12,    %r8
        negq    %r8                        /* -jStep            */
        movq    %r14,    %r13
        imulq   %r12,    %r13              /* iStep = 8n*n      */
        movq    %r13,    %r9
        negq    %r9                        /* -iStep            */

        vbroadcastsd .LC0(%rip), %ymm14    /* 0.125 in all lanes */

        testq   %r15,    %r15
        jz      .Ldone

        .p2align 4
.Ltstep:
        SWEEP   %rbx,    %rbp              /* B <- A */
        SWEEP   %rbp,    %rbx              /* A <- B */
        decq    %r15
        jnz     .Ltstep

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   heat3d, .-heat3d

        .section .rodata.cst8, "aM", @progbits, 8
        .align 8
.LC0:
        .double 0.125

        .section .note.GNU-stack, "", @progbits
