/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * rdi = tsteps, rsi = n, rdx = A, rcx = B   (System V AMD64)
 *
 * A and B are n x n x n arrays, element (i,j,k) at index (i*n + j)*n + k.
 * Per time step:
 *   B[i][j][k] = A[i][j][k]
 *              + 0.125*(A[i+1][j][k] - 2A[i][j][k] + A[i-1][j][k])
 *              + 0.125*(A[i][j+1][k] - 2A[i][j][k] + A[i][j-1][k])
 *              + 0.125*(A[i][j][k+1] - 2A[i][j][k] + A[i][j][k-1]);
 * for 1 <= i,j,k <= n-2, then the same stencil from B back into A.
 * Boundary elements are never written.
 *
 * The innermost (k) loop is vectorized with AVX (4 doubles per iteration),
 * with a scalar tail. GNU as, AT&T syntax.
 */

    .text
    .p2align 5
    .globl heat3d
    .type  heat3d, @function
heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $32, %rsp                 /* stack slots: 0=jcount 8=icount 16=vcount 24=tailcount */

    movq  %rdi, %rbx                /* rbx = remaining tsteps            */
    movq  %rsi, %rbp                /* rbp = n                           */
    movq  %rdx, %r12                /* r12 = A                           */
    movq  %rcx, %r13                /* r13 = B                           */

    /* r8 = row stride in bytes = n*8 */
    movq  %rbp, %rax
    shlq  $3, %rax
    movq  %rax, %r8
    /* r9 = slice stride in bytes = n*n*8 */
    imulq %rbp, %rax
    movq  %rax, %r9

    /* K = n-2 interior elements along k; vcount = K/4, tailcount = K%4 */
    movq  %rbp, %rax
    subq  $2, %rax
    movq  %rax, %rdx
    andq  $3, %rdx
    movq  %rdx, 24(%rsp)            /* tailcount = (n-2) & 3 */
    shrq  $2, %rax
    movq  %rax, 16(%rsp)            /* vcount    = (n-2) / 4 */

    /* constants: ymm15 = 2.0, ymm14 = 0.125 (low xmm lanes usable for scalars) */
    vbroadcastsd .LCtwo(%rip), %ymm15
    vbroadcastsd .LCeighth(%rip), %ymm14

    /* ---------------- time step loop: B <- stencil(A), then A <- stencil(B) */
.Ltime_loop:
    movq  %r12, %r14                /* r14 = src = A */
    movq  %r13, %r15                /* r15 = dst = B */
    jmp  .Lpass_body

.Lsecond_pass:
    movq  %r13, %r14                /* r14 = src = B */
    movq  %r12, %r15                /* r15 = dst = A */

.Lpass_body:
    /* i-loop counter = n-2 */
    movq  %rbp, %rax
    subq  $2, %rax
    movq  %rax, 8(%rsp)

.Li_loop:
    /* rdx = src + (i*n*n + n)*8   (row i, j=1, k=0) */
    movq  8(%rsp), %rcx
    imulq %r9, %rcx                 /* i * slice stride */
    leaq  (%r14,%rcx,1), %rdx
    addq  %r8, %rdx
    /* rax = dst + same offset */
    leaq  (%r15,%rcx,1), %rax
    addq  %r8, %rax
    /* j-loop counter = n-2 */
    movq  %rbp, %rcx
    subq  $2, %rcx
    movq  %rcx, (%rsp)

.Lj_loop:
    /* set up k-loop pointers */
    leaq  8(%rdx), %rdi             /* rdi = cur (k=1)          */
    leaq  8(%rax), %r10             /* r10 = dst cur (k=1)      */
    movq  %rdx, %rsi
    subq  %r8, %rsi
    addq  $8, %rsi                  /* rsi = (i, j-1, k=1)      */
    movq  %rdx, %rcx
    subq  %r9, %rcx
    addq  $8, %rcx                  /* rcx = (i-1, j, k=1)      */

    /* ---- vectorized k loop: 4 points per iteration ---- */
    movq  16(%rsp), %r11
    testq %r11, %r11
    jz    .Lk_done
.p2align 5
.Lk_vec:
    vmovupd (%rdi), %ymm0           /* A(i,j,k)      */
    vmovupd 8(%rdi), %ymm1          /* A(i,j,k+1)    */
    vmovupd -8(%rdi), %ymm2         /* A(i,j,k-1)    */
    vmovupd (%rsi), %ymm3           /* A(i,j-1,k)    */
    vmovupd (%rdi,%r8,1), %ymm4     /* A(i,j+1,k)    */
    vmovupd (%rcx), %ymm5           /* A(i-1,j,k)    */
    vmovupd (%rdi,%r9,1), %ymm6     /* A(i+1,j,k)    */

    vmulpd  %ymm15, %ymm0, %ymm7    /* 2*A           */
    vsubpd  %ymm7, %ymm1, %ymm1     /* A(k+1) - 2A   */
    vaddpd  %ymm2, %ymm1, %ymm1     /* + A(k-1)      */
    vmulpd  %ymm14, %ymm1, %ymm1    /* 0.125 * ...   */

    vsubpd  %ymm7, %ymm4, %ymm4     /* A(j+1) - 2A   */
    vaddpd  %ymm3, %ymm4, %ymm4     /* + A(j-1)      */
    vmulpd  %ymm14, %ymm4, %ymm4    /* 0.125 * ...   */

    vsubpd  %ymm7, %ymm6, %ymm6     /* A(i+1) - 2A   */
    vaddpd  %ymm5, %ymm6, %ymm6     /* + A(i-1)      */
    vmulpd  %ymm14, %ymm6, %ymm6    /* 0.125 * ...   */

    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1     /* + A(i,j,k)    */
    vmovupd %ymm1, (%r10)

    addq  $32, %rdi
    addq  $32, %rsi
    addq  $32, %rcx
    addq  $32, %r10
    decq  %r11
    jnz   .Lk_vec

.Lk_done:
    /* ---- scalar k tail: tailcount points ---- */
    movq  24(%rsp), %r11
    testq %r11, %r11
    jz    .Lk_end
.Lk_scal:
    vmovsd  (%rdi), %xmm0           /* A(i,j,k)      */
    vmovsd  8(%rdi), %xmm1          /* A(i,j,k+1)    */
    vmovsd  -8(%rdi), %xmm2         /* A(i,j,k-1)    */
    vmovsd  (%rsi), %xmm3           /* A(i,j-1,k)    */
    vmovsd  (%rdi,%r8,1), %xmm4     /* A(i,j+1,k)    */
    vmovsd  (%rcx), %xmm5           /* A(i-1,j,k)    */
    vmovsd  (%rdi,%r9,1), %xmm6     /* A(i+1,j,k)    */

    vmulsd  %xmm15, %xmm0, %xmm7    /* 2*A           */
    vsubsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1

    vsubsd  %xmm7, %xmm4, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmulsd  %xmm14, %xmm4, %xmm4

    vsubsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmulsd  %xmm14, %xmm6, %xmm6

    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm6, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10)

    addq  $8, %rdi
    addq  $8, %rsi
    addq  $8, %rcx
    addq  $8, %r10
    decq  %r11
    jnz   .Lk_scal

.Lk_end:
    /* advance to next j row */
    addq  %r8, %rdx
    addq  %r8, %rax
    decq  (%rsp)
    jnz   .Lj_loop

    decq  8(%rsp)
    jnz   .Li_loop

    /* pass done: did we just write B (first half) or A (second half)? */
    cmpq  %r12, %r14
    je    .Lsecond_pass             /* src was A -> now do B -> A */
    decq  %rbx
    jnz   .Ltime_loop               /* full time step finished    */

.Ldone:
    vzeroupper
    addq  $32, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret
.Lfe1:
    .size heat3d, .Lfe1-heat3d

    .section .rodata
.LCtwo:
    .double 2.0
.LCeighth:
    .double 0.125

    .section .note.GNU-stack,"",@progbits
