/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * 3D heat stencil, index (i,j,k) at ((i*n)+j)*n + k.
 * For each of tsteps steps:
 *   B interior <- f(A), then A interior <- f(B),
 *   where f(x)[i][j][k] = x[i][j][k]
 *         + 0.125*(x[i+1][j][k] - 2*x[i][j][k] + x[i-1][j][k])
 *         + 0.125*(x[i][j+1][k] - 2*x[i][j][k] + x[i][j-1][k])
 *         + 0.125*(x[i][j][k+1] - 2*x[i][j][k] + x[i][j][k-1])
 *
 * GNU assembler, AT&T syntax, System V ABI.
 */

    .text
    .globl  heat3d
    .type   heat3d, @function

    .section .rodata
.Lc125:
    .double 0.125
    .double 0.125
    .double 0.125
    .double 0.125

    .text

/*
 * STENCIL SRC, DST
 *
 * Computes: DST[i][j][k] = stencil of SRC, for 1 <= i,j,k <= n-2.
 *
 * Register usage (set up by heat3d and preserved by the macro):
 *   %rbx = 8*n      (row stride in bytes)
 *   %r14 = 8*n*n    (plane stride in bytes)
 *   %r15 = n
 *   %r12/%r13 are passed in as \SRC / \DST.
 *
 * Scratch registers used inside the macro:
 *   %rbp = vector-loop k bound, %rcx = i countdown, %r11 = j countdown,
 *   %r8  = pc  (row pointer (i,j,0)),
 *   %r9  = pm  (row (i-1,j,0)),  %r10 = pp (row (i+1,j,0)),
 *   %rdi = qm  (row (i,j-1,0)),  %rsi = qp (row (i,j+1,0)),
 *   %rax = corresponding row pointer in DST,
 *   %rdx = byte offset "one past" the current k position:
 *          for element k, center address = pc + rdx - 8, so
 *          A[k-1] = -16(%reg,%rdx), A[k] = -8(%reg,%rdx), A[k+1] = (%reg,%rdx).
 *
 * Note: %rbp must be reloaded by the caller between macro invocations
 * (it is used as scratch); the tstep counter lives in a stack slot.
 */
.macro STENCIL SRC, DST
    lea     -32(%rbx), %rbp          /* vector loop bound: rdx <= 8n-32 */
    lea     -2(%r15), %rcx           /* m = n-2 iterations on i */
    lea     (\SRC,%r14,1), %r8       /* pc = SRC + 1*plane  (i = 1) */
.Li\@:
    lea     -2(%r15), %r11           /* m = n-2 iterations on j */
.Lj\@:
    add     %rbx, %r8                /* advance pc to (i, j, 0) */
    mov     %r8, %r9
    sub     %r14, %r9                /* pm = pc - plane      (i-1 row) */
    lea     (%r8,%r14,1), %r10       /* pp = pc + plane      (i+1 row) */
    mov     %r8, %rdi
    sub     %rbx, %rdi               /* qm = pc - rowbytes   (j-1 row) */
    lea     (%r8,%rbx,1), %rsi       /* qp = pc + rowbytes   (j+1 row) */
    mov     %r8, %rax
    sub     \SRC, %rax
    add     \DST, %rax               /* matching row pointer in DST */

    /* ---- k loop, vectorized (blocks of 4 doubles), may be empty ---- */
    mov     $16, %edx
    cmp     %rbp, %rdx
    jg      .Lkx\@
.Lkv\@:
    vmovupd -8(%r8,%rdx), %ymm4      /* center */
    vaddpd  %ymm4, %ymm4, %ymm4      /* 2*center (exact) */
    /* term1 = 0.125*((A[i+1] - 2c) + A[i-1]) */
    vmovupd -8(%r10,%rdx), %ymm0
    vsubpd  %ymm4, %ymm0, %ymm0
    vaddpd  -8(%r9,%rdx), %ymm0, %ymm0
    vmulpd  %ymm12, %ymm0, %ymm0
    vmovupd -8(%r8,%rdx), %ymm5
    vaddpd  %ymm0, %ymm5, %ymm5      /* acc = c + term1 */
    /* term2 = 0.125*((A[j+1] - 2c) + A[j-1]) */
    vmovupd -8(%rsi,%rdx), %ymm0
    vsubpd  %ymm4, %ymm0, %ymm0
    vaddpd  -8(%rdi,%rdx), %ymm0, %ymm0
    vmulpd  %ymm12, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm5, %ymm5
    /* term3 = 0.125*((A[k+1] - 2c) + A[k-1]) */
    vmovupd (%r8,%rdx), %ymm0
    vsubpd  %ymm4, %ymm0, %ymm0
    vaddpd  -16(%r8,%rdx), %ymm0, %ymm0
    vmulpd  %ymm12, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm5, %ymm5
    vmovupd %ymm5, -8(%rax,%rdx)
    add     $32, %rdx
    cmp     %rbp, %rdx
    jle     .Lkv\@
.Lkx\@:
    cmp     %rbx, %rdx
    jge     .Lkd\@                   /* no tail elements left */
.Lkt\@:
    /* ---- scalar tail (1..3 remaining interior k values) ---- */
    vmovsd  -8(%r8,%rdx), %xmm4
    vaddsd  %xmm4, %xmm4, %xmm4
    vmovsd  -8(%r10,%rdx), %xmm0
    vsubsd  %xmm4, %xmm0, %xmm0
    vaddsd  -8(%r9,%rdx), %xmm0, %xmm0
    vmulsd  %xmm12, %xmm0, %xmm0
    vmovsd  -8(%r8,%rdx), %xmm5
    vaddsd  %xmm0, %xmm5, %xmm5
    vmovsd  -8(%rsi,%rdx), %xmm0
    vsubsd  %xmm4, %xmm0, %xmm0
    vaddsd  -8(%rdi,%rdx), %xmm0, %xmm0
    vmulsd  %xmm12, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm5, %xmm5
    vmovsd  (%r8,%rdx), %xmm0
    vsubsd  %xmm4, %xmm0, %xmm0
    vaddsd  -16(%r8,%rdx), %xmm0, %xmm0
    vmulsd  %xmm12, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm5, %xmm5
    vmovsd  %xmm5, -8(%rax,%rdx)
    add     $8, %rdx
    cmp     %rbx, %rdx
    jl      .Lkt\@
.Lkd\@:
    dec     %r11
    jnz     .Lj\@
    /*
     * After the j loop: pc = SRC + i*plane + (n-2)*row.
     * The next i needs pc = SRC + (i+1)*plane, and since
     * plane = n*row, the correction is +2*row.
     */
    add     %rbx, %r8
    add     %rbx, %r8
    dec     %rcx
    jnz     .Li\@
.endm

heat3d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $16, %rsp                /* slot for timestep counter */

    /* %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B */
    mov     %rdi, (%rsp)             /* timestep countdown */
    mov     %rsi, %r15               /* n */
    mov     %rsi, %rbx
    shl     $3, %rbx                 /* row stride  = 8*n bytes */
    mov     %rbx, %r14
    imul    %r15, %r14               /* plane stride = 8*n*n bytes */
    mov     %rdx, %r12               /* A */
    mov     %rcx, %r13               /* B */

    /* %ymm12 low lane = 0.125 (also used as scalar constant) */
    vmovupd .Lc125(%rip), %ymm12

.Ltime:
    STENCIL %r12, %r13               /* B <- f(A) */
    STENCIL %r13, %r12               /* A <- f(B) */
    mov     (%rsp), %rax
    dec     %rax
    mov     %rax, (%rsp)
    jne     .Ltime

    add     $16, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   heat3d, .-heat3d
