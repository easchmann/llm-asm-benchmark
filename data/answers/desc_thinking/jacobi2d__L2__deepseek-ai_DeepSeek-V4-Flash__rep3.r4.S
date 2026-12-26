    .text
    .globl jacobi2d
    .type jacobi2d, @function

/* 
   void jacobi2d(long tsteps, long n, double *A, double *B)
   rdi = tsteps, rsi = n, rdx = A, rcx = B
   Row-major: index (i,j) at A + i*n + j
   Only interior 1..n-2 are updated.
*/

jacobi2d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    /* r14 = row stride in bytes = n*8 */
    movq    %rsi, %rax
    shlq    $3, %rax
    movq    %rax, %r14

    /* r8 = n-2 */
    leaq    -2(%rsi), %r8

    /* vector iterations = (n-2) / 4 */
    movq    %r8, %r9
    shrq    $2, %r9

    /* remainder = (n-2) % 4 */
    movq    %r8, %r10
    andq    $3, %r10

    /* broadcast 0.2 into ymm0 */
    vbroadcastsd .LC0(%rip), %ymm0

    /* outer loop */
    movq    %rdi, %r15          /* r15 = tsteps */
.Ltstep:
    testq   %r15, %r15
    jz      .Ldone

    /* ---- A -> B phase ---- */
    movq    $1, %r11            /* i = 1 */
.Lrow_AtoB:
    cmpq    %rsi, %r11
    jge     .Lphase_BtoA

    /* compute row pointers for A */
    movq    %r14, %rax
    imulq   %r11, %rax          /* i*stride */
    movq    %rax, %r12          /* r12 = i*stride */
    subq    %r14, %rax
    movq    %rdx, %r13
    addq    %rax, %r13          /* r13 = A + (i-1)*stride */
    movq    %r12, %rax
    addq    %rdx, %rax          /* A + i*stride */
    movq    %rax, %r12          /* r12 = A + i*stride */
    addq    %r14, %rax          /* A + (i+1)*stride */
    movq    %rax, %rbx          /* rbx = A + (i+1)*stride */

    /* B row pointer = B + i*stride */
    movq    %r14, %rax
    imulq   %r11, %rax
    addq    %rcx, %rax          /* B + i*stride */
    movq    %rax, %rbp          /* rbp = B + i*stride */

    /* j = 1 */
    movq    $1, %r8

.Linner_AtoB_vec:
    cmpq    %r9, %r8
    jae     .Lscalar_AtoB

    /* vector load for 4 points starting at j */
    vmovupd (%r12, %r8, 8), %ymm1        /* A[i][j..j+3] */
    vmovupd -8(%r12, %r8, 8), %ymm2      /* A[i][j-1..j+2] */
    vmovupd 8(%r12, %r8, 8), %ymm3       /* A[i][j+1..j+4] */

    /* A[i-1] row = r13 */
    vmovupd (%r13, %r8, 8), %ymm4        /* A[i-1][j..j+3] */

    /* A[i+1] row = rbx */
    vmovupd (%rbx, %r8, 8), %ymm5        /* A[i+1][j..j+3] */

    /* sum */
    vaddpd  %ymm2, %ymm1, %ymm6
    vaddpd  %ymm3, %ymm6, %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmulpd  %ymm0, %ymm6, %ymm6

    /* store to B */
    vmovupd %ymm6, (%rbp, %r8, 8)

    addq    $4, %r8
    jmp     .Linner_AtoB_vec

.Lscalar_AtoB:
    /* remainder scalar loop */
    movq    %r10, %rax
    testq   %rax, %rax
    jz      .Lnext_row_AtoB

    movq    %r12, %rdi          /* A[i] */
    movq    %r13, %rsi          /* A[i-1] */
    movq    %rbx, %rdx          /* A[i+1] */
    movq    %rbp, %r12          /* B[i] - reuse r12 */

.Lscalar_loop_AtoB:
    vmovsd  (%rdi, %r8, 8), %xmm1
    vmovsd  -8(%rdi, %r8, 8), %xmm2
    vmovsd  8(%rdi, %r8, 8), %xmm3
    vmovsd  (%rsi, %r8, 8), %xmm4
    vmovsd  (%rdx, %r8, 8), %xmm5

    vaddsd  %xmm2, %xmm1, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6
    vmovsd  %xmm6, (%r12, %r8, 8)

    incq    %r8
    decq    %rax
    jnz     .Lscalar_loop_AtoB

.Lnext_row_AtoB:
    incq    %r11
    jmp     .Lrow_AtoB

    /* ---- B -> A phase ---- */
.Lphase_BtoA:
    movq    $1, %r11            /* i = 1 */
.Lrow_BtoA:
    cmpq    %rsi, %r11
    jge     .Lend_tstep

    /* compute B row pointers */
    movq    %r14, %rax
    imulq   %r11, %rax          /* i*stride */
    movq    %rax, %r12          /* i*stride */
    subq    %r14, %rax
    movq    %rcx, %r13
    addq    %rax, %r13          /* B + (i-1)*stride */
    movq    %r12, %rax
    addq    %rcx, %rax          /* B + i*stride */
    movq    %rax, %r12          /* B + i*stride */
    addq    %r14, %rax          /* B + (i+1)*stride */
    movq    %rax, %rbx          /* B + (i+1)*stride */

    /* A row pointer = A + i*stride */
    movq    %r14, %rax
    imulq   %r11, %rax
    addq    %rdx, %rax
    movq    %rax, %rbp          /* A center row */

    movq    $1, %r8

.Linner_BtoA_vec:
    cmpq    %r9, %r8
    jae     .Lscalar_BtoA

    vmovupd (%r12, %r8, 8), %ymm1        /* B[i][j..j+3] */
    vmovupd -8(%r12, %r8, 8), %ymm2
    vmovupd 8(%r12, %r8, 8), %ymm3
    vmovupd (%r13, %r8, 8), %ymm4        /* B[i-1] */
    vmovupd (%rbx, %r8, 8), %ymm5        /* B[i+1] */

    vaddpd  %ymm2, %ymm1, %ymm6
    vaddpd  %ymm3, %ymm6, %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmulpd  %ymm0, %ymm6, %ymm6
    vmovupd %ymm6, (%rbp, %r8, 8)

    addq    $4, %r8
    jmp     .Linner_BtoA_vec

.Lscalar_BtoA:
    movq    %r10, %rax
    testq   %rax, %rax
    jz      .Lnext_row_BtoA

    movq    %r12, %rdi          /* B[i] */
    movq    %r13, %rsi          /* B[i-1] */
    movq    %rbx, %rdx          /* B[i+1] */
    movq    %rbp, %r12          /* A[i] - reuse r12 */

.Lscalar_loop_BtoA:
    vmovsd  (%rdi, %r8, 8), %xmm1
    vmovsd  -8(%rdi, %r8, 8), %xmm2
    vmovsd  8(%rdi, %r8, 8), %xmm3
    vmovsd  (%rsi, %r8, 8), %xmm4
    vmovsd  (%rdx, %r8, 8), %xmm5

    vaddsd  %xmm2, %xmm1, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6
    vmovsd  %xmm6, (%r12, %r8, 8)

    incq    %r8
    decq    %rax
    jnz     .Lscalar_loop_BtoA

.Lnext_row_BtoA:
    incq    %r11
    jmp     .Lrow_BtoA

.Lend_tstep:
    decq    %r15
    jmp     .Ltstep

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size jacobi2d, .-jacobi2d

    .section .rodata
.LC0:
    .double 0.2
