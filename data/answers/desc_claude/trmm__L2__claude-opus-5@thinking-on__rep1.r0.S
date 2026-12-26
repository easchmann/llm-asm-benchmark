/* call-id: 679898
 *
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 *   B := alpha * A^T * B
 *
 * A is m x m, unit lower triangular (diagonal implicit 1, only k > i
 * entries A[k][i] are used), B is m x n, both row-major.
 *
 * Mathematically:
 *   B_out[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
 *
 * Rows i are produced in increasing order, and row i only reads rows
 * k > i which have not been modified yet, so the update is done in place.
 *
 * Inner structure: for each row i, the j range is blocked (16 / 4 / 1
 * doubles); each block of row i is accumulated in registers while
 * sweeping k, then scaled by alpha and stored once.
 *
 * SysV: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
 */

        .text
        .globl  trmm
        .type   trmm,@function
trmm:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        testq   %rdi, %rdi              /* m <= 0 ? */
        jle     .Ldone
        testq   %rsi, %rsi              /* n <= 0 ? */
        jle     .Ldone

        vbroadcastsd %xmm0, %ymm15      /* ymm15 = alpha x4 */

        movq    %rsi, %r8
        shlq    $3, %r8                 /* r8 = n*8  (B row stride, bytes) */
        movq    %rdi, %r9
        shlq    $3, %r9                 /* r9 = m*8  (A row stride, bytes) */

        movq    %rdx, %r12              /* unused placeholder (A base) */
        leaq    (%rdx,%r9), %r13        /* r13 = &A[1][0] = &A[i+1][i], i=0 */
        movq    %rdi, %r14
        decq    %r14                    /* r14 = kc = m-1-i */
        movq    %rcx, %r11              /* r11 = &B[i][0] */
        movq    %rdi, %r10              /* r10 = outer trip count = m */

/* ===================== loop over rows i ===================== */
.Li_loop:
        leaq    (%r11,%r8), %r15        /* r15 = &B[i+1][0] */
        movq    %rsi, %rdx              /* rdx = remaining j count */
        xorq    %rbx, %rbx              /* rbx = j byte offset */

/* ---------- 16 doubles per iteration ---------- */
.Lj16:
        cmpq    $16, %rdx
        jl      .Lj4

        vmovupd (%r11,%rbx), %ymm0
        vmovupd 32(%r11,%rbx), %ymm1
        vmovupd 64(%r11,%rbx), %ymm2
        vmovupd 96(%r11,%rbx), %ymm3

        movq    %r14, %rdi              /* k iterations */
        testq   %rdi, %rdi
        jz      .Lj16_scale
        movq    %r13, %rcx              /* pa = &A[i+1][i] */
        leaq    (%r15,%rbx), %rax       /* pb = &B[i+1][j] */
.Lk16:
        vbroadcastsd (%rcx), %ymm4
        vmulpd  (%rax), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmulpd  32(%rax), %ymm4, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1
        vmulpd  64(%rax), %ymm4, %ymm7
        vaddpd  %ymm7, %ymm2, %ymm2
        vmulpd  96(%rax), %ymm4, %ymm8
        vaddpd  %ymm8, %ymm3, %ymm3
        addq    %r9, %rcx
        addq    %r8, %rax
        decq    %rdi
        jnz     .Lk16
.Lj16_scale:
        vmulpd  %ymm15, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm1, %ymm1
        vmulpd  %ymm15, %ymm2, %ymm2
        vmulpd  %ymm15, %ymm3, %ymm3
        vmovupd %ymm0, (%r11,%rbx)
        vmovupd %ymm1, 32(%r11,%rbx)
        vmovupd %ymm2, 64(%r11,%rbx)
        vmovupd %ymm3, 96(%r11,%rbx)

        addq    $128, %rbx
        subq    $16, %rdx
        jmp     .Lj16

/* ---------- 4 doubles per iteration ---------- */
.Lj4:
        cmpq    $4, %rdx
        jl      .Lj1

        vmovupd (%r11,%rbx), %ymm0

        movq    %r14, %rdi
        testq   %rdi, %rdi
        jz      .Lj4_scale
        movq    %r13, %rcx
        leaq    (%r15,%rbx), %rax
.Lk4:
        vbroadcastsd (%rcx), %ymm4
        vmulpd  (%rax), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        addq    %r9, %rcx
        addq    %r8, %rax
        decq    %rdi
        jnz     .Lk4
.Lj4_scale:
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%rbx)

        addq    $32, %rbx
        subq    $4, %rdx
        jmp     .Lj4

/* ---------- scalar tail ---------- */
.Lj1:
        testq   %rdx, %rdx
        jz      .Lj_done

        vmovsd  (%r11,%rbx), %xmm0

        movq    %r14, %rdi
        testq   %rdi, %rdi
        jz      .Lj1_scale
        movq    %r13, %rcx
        leaq    (%r15,%rbx), %rax
.Lk1:
        vmovsd  (%rcx), %xmm4
        vmulsd  (%rax), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        addq    %r9, %rcx
        addq    %r8, %rax
        decq    %rdi
        jnz     .Lk1
.Lj1_scale:
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11,%rbx)

        addq    $8, %rbx
        decq    %rdx
        jmp     .Lj1

.Lj_done:
        addq    %r8, %r11               /* B row i -> i+1 */
        leaq    8(%r13,%r9), %r13       /* &A[i+1][i] -> &A[i+2][i+1] */
        decq    %r14                    /* kc-- */
        decq    %r10
        jnz     .Li_loop

        vzeroupper
.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   trmm,.-trmm
        .section .note.GNU-stack,"",@progbits
