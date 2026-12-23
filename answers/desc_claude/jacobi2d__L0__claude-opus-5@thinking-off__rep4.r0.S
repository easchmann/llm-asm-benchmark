    .text
    .globl jacobi2d
    .type  jacobi2d, @function

/* void jacobi2d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 */
jacobi2d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* if (n < 3) nothing to do (interior empty) */
    cmpq    $3, %rsi
    jl      .Ldone

    movq    %rdi, %r14          /* tsteps */
    movq    %rsi, %r15          /* n */
    movq    %rdx, %r12          /* A */
    movq    %rcx, %r13          /* B */

    /* broadcast 0.2 into ymm15 */
    movq    $0x3FC999999999999A, %rax
    vmovq   %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15

    /* inner count = n - 2  (>= 1) */
    movq    %r15, %rbx
    subq    $2, %rbx            /* rbx = n-2 : number of j values */

.Ltloop:
    /* ---- sweep 1: src = A (r12), dst = B (r13) ---- */
    movq    %r12, %rdi
    movq    %r13, %rsi
    call    .Lsweep

    /* ---- sweep 2: src = B (r13), dst = A (r12) ---- */
    movq    %r13, %rdi
    movq    %r12, %rsi
    call    .Lsweep

    decq    %r14
    jnz     .Ltloop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* ------------------------------------------------------------------
 * .Lsweep : internal helper (not an external call; reached via `call`
 *           within this same function body).
 *   rdi = src base, rsi = dst base
 *   r15 = n, rbx = n-2, ymm15 = {0.2,...}
 *   clobbers: rax, rcx, rdx, r8, r9, r10, r11, xmm/ymm0-14
 * ------------------------------------------------------------------ */
.Lsweep:
    movq    %r15, %r11
    shlq    $3, %r11            /* r11 = n*8 = row stride in bytes */

    /* row pointers for i = 1:
     *   r8  = &src[1*n + 0]
     *   r9  = &dst[1*n + 0]
     */
    leaq    (%rdi,%r11), %r8
    leaq    (%rsi,%r11), %r9

    movq    %r15, %r10
    subq    $2, %r10            /* r10 = n-2 = number of i rows */

.Lirow:
    /* within a row:
     *   rax = byte offset of current j (starts at 8 for j=1)
     *   rcx = remaining j count
     */
    movq    $8, %rax
    movq    %rbx, %rcx

    cmpq    $4, %rcx
    jb      .Ltail

.Lvec:
    /* center and horizontal neighbours */
    vmovupd (%r8,%rax), %ymm0           /* src[i][j]   */
    vmovupd -8(%r8,%rax), %ymm1         /* src[i][j-1] */
    vmovupd 8(%r8,%rax), %ymm2          /* src[i][j+1] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0

    /* vertical neighbours */
    movq    %r8, %rdx
    subq    %r11, %rdx
    vmovupd (%rdx,%rax), %ymm3          /* src[i-1][j] */
    vaddpd  %ymm3, %ymm0, %ymm0
    movq    %r8, %rdx
    addq    %r11, %rdx
    vmovupd (%rdx,%rax), %ymm4          /* src[i+1][j] */
    vaddpd  %ymm4, %ymm0, %ymm0

    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rax)

    addq    $32, %rax
    subq    $4, %rcx
    cmpq    $4, %rcx
    jae     .Lvec

.Ltail:
    testq   %rcx, %rcx
    jz      .Lrowdone

.Lscalar:
    vmovsd  (%r8,%rax), %xmm0
    vaddsd  -8(%r8,%rax), %xmm0, %xmm0
    vaddsd  8(%r8,%rax), %xmm0, %xmm0
    movq    %r8, %rdx
    subq    %r11, %rdx
    vaddsd  (%rdx,%rax), %xmm0, %xmm0
    movq    %r8, %rdx
    addq    %r11, %rdx
    vaddsd  (%rdx,%rax), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rax)

    addq    $8, %rax
    decq    %rcx
    jnz     .Lscalar

.Lrowdone:
    addq    %r11, %r8
    addq    %r11, %r9
    decq    %r10
    jnz     .Lirow

    ret

    .size  jacobi2d, .-jacobi2d
    .section .note.GNU-stack,"",@progbits
