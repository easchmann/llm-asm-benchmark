/* jacobi2d(long tsteps, long n, double *A, double *B)
 * System V: rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * No calls of any kind are made.  One loop body performs a full pass
 * (src -> dst over the interior) and then swaps the roles of A and B;
 * the body is executed exactly 2*tsteps times.
 *
 * Vectorization: 4 doubles per iteration with AVX2 (ymm), plus a scalar
 * tail of at most 3 columns.  Multiplication is by the literal double 0.2
 * (0x3FC999999999999A), matching the C semantics of "0.2 * (...)".
 * Addends are accumulated in the order given by the specification.
 */

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function

jacobi2d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15
        addq    %rdi, %r15              /* r15 = 2*tsteps :  #passes */

        movq    %rsi, %r12              /* r12 = n         (kept) */
        imulq   $8, %rsi, %r13          /* r13 = 8*n   row stride (kept) */

        movq    %rdx, %r14              /* r14 = P0 : src of current pass */
        movq    %rcx, %rbp              /* rbp = P1 : dst of current pass */

        vbroadcastsd .Lconst_pointtwo(%rip), %ymm15
        vmovsd  .Lconst_pointtwo(%rip), %xmm14

        testq   %r15, %r15
        jle     .Ldone

/* ---- one complete pass:  P1 <- 0.2 * (5-point stencil of P0) ------------ */
.Lpass_top:
        /* walks start at column index j = 1 of their respective rows */
        movq    %r14, %rdx
        addq    $8, %rdx                /* top[ j ] : row i-1 (row 0 first) */
        movq    %rbp, %rdi
        addq    $8, %rdi                /* dst[ j ] : row i   (row 1 first) */
        movq    %rdx, %rcx
        addq    %r13, %rcx              /* mid[ j ] : row i                  */
        movq    %rcx, %rsi
        addq    %r13, %rsi              /* bot[ j ] : row i+1                */

        movq    %r12, %r10
        subq    $2, %r10                /* row loop count = n-2 */

.Lrow_start:
        movq    %r12, %rax
        subq    $2, %rax                /* w = n-2 columns */
        movq    %rax, %rbx
        shrq    $2, %rbx                /* #AVX2 chunks of 4 columns */
        andq    $3, %rax
        movq    %rax, %r11              /* remaining scalar columns */

        movq    %rbx, %rax
        testq   %rax, %rax
        jz      .Ltail_begin

        .p2align 4
.Lvec_loop:
        /* mid[j-1..j+2], mid[j..j+3], mid[j+1..j+4],
           top[j..j+3],  bot[j..j+3]                               */
        vmovupd  -8(%rcx), %ymm0
        vmovupd   (%rcx),  %ymm1
        vmovupd   8(%rcx), %ymm2
        vmovupd   (%rdx),  %ymm3
        vmovupd   (%rsi),  %ymm4

        /* sum = mid + mid[j-1..] + mid[j+1..] + bot + top  (as specified) */
        vaddpd   %ymm1, %ymm0, %ymm5
        vaddpd   %ymm2, %ymm5, %ymm5
        vaddpd   %ymm4, %ymm5, %ymm5
        vaddpd   %ymm3, %ymm5, %ymm5
        vmulpd   %ymm15, %ymm5, %ymm5
        vmovupd  %ymm5, (%rdi)

        addq    $32, %rcx
        addq    $32, %rdx
        addq    $32, %rsi
        addq    $32, %rdi
        decq    %rax
        jnz     .Lvec_loop

.Ltail_begin:
        testq   %r11, %r11
        jz      .Lrow_next

        .p2align 4
.Ltail_loop:
        vmovsd  -8(%rcx), %xmm0        /* mid[j-1] */
        vmovsd   (%rcx),  %xmm1        /* mid[j]   */
        vmovsd   8(%rcx), %xmm2        /* mid[j+1] */
        vmovsd   (%rdx),  %xmm3        /* top[j]   */
        vmovsd   (%rsi),  %xmm4        /* bot[j]   */

        vaddsd  %xmm1, %xmm0, %xmm5
        vaddsd  %xmm2, %xmm5, %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm3, %xmm5, %xmm5
        vmulsd  %xmm14, %xmm5, %xmm5
        vmovsd  %xmm5, (%rdi)

        addq    $8, %rcx
        addq    $8, %rdx
        addq    $8, %rsi
        addq    $8, %rdi
        decq    %r11
        jnz     .Ltail_loop

.Lrow_next:
        /* from end-of-row back to start-of-next-row :
           stride - w*8 = 8n - 8(n-2) = 16 bytes for every walker */
        addq    $16, %rcx
        addq    $16, %rdx
        addq    $16, %rsi
        addq    $16, %rdi
        decq    %r10
        jnz     .Lrow_start

        /* swap roles: next pass writes the other array */
        xchg    %r14, %rbp
        decq    %r15
        jg      .Lpass_top

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .align  8
.Lconst_pointtwo:
        .quad   0x3FC999999999999A      /* 0.2 (IEEE-754 double) */
