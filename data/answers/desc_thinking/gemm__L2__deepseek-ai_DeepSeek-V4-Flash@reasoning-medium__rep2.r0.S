/* x86-64 assembly implementation of gemm:
   C = alpha * A * B + beta * C
   Matrices in row-major order. */

    .text
    .globl gemm
    .type gemm, @function

gemm:
    /* Save callee-saved registers and set up frame. */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    /* Store alpha and beta in our stack frame. */
    movsd   %xmm0, 0(%rsp)   /* alpha */
    movsd   %xmm1, 8(%rsp)   /* beta  */

    /* Broad cast beta into ymm6 for vector scale. */
    vbroadcastsd 8(%rsp), %ymm6

    /* Move loop counters into callee-saved registers. */
    movq    %rdi, %r12       /* ni */
    movq    %rsi, %r13       /* nj */
    movq    %rdx, %r14       /* nk */

    /* Keep base pointers: C in rcx, A in r8, B in r9. */

    /* Compute vector_end = nj - (nj % 4). */
    movq    %r13, %rax
    andq    $-4, %rax
    movq    %rax, 32(%rsp)

    /* i = 0 */
    xorl    %ebx, %ebx

.Li_loop:
    cmpq    %r12, %rbx
    jge     .Lend

    /* Compute C_row = C + i * nj * 8 */
    movq    %rbx, %rax
    imulq   %r13, %rax
    salq    $3, %rax
    leaq    (%rcx, %rax), %r15   /* r15 = C_row */

    /* Compute A_row = A + i * nk * 8 */
    movq    %rbx, %rax
    imulq   %r14, %rax
    salq    $3, %rax
    leaq    (%r8, %rax), %r10    /* r10 = A_row */

    /* j = 0 */
    xorl    %r11d, %r11d

    /* Vector loop over columns: process 4 doubles at a time */
.Lj_loop:
    movq    32(%rsp), %rax
    cmpq    %rax, %r11
    jge     .Lj_scalar_start

    /* Load C[j..j+3] and scale by beta */
    movq    %r15, %rax
    leaq    (%rax, %r11, 8), %rax
    vmovupd (%rax), %ymm0
    vmulpd  %ymm6, %ymm0, %ymm0   /* ymm0 = beta * C */

    /* k = 0 */
    xorl    %edx, %edx
.Lk_loop:
    cmpq    %r14, %rdx
    jge     .Lk_done

    /* a = alpha * A_row[k] */
    movq    %r10, %rax
    movsd   (%rax, %rdx, 8), %xmm1
    vmulsd  0(%rsp), %xmm1, %xmm1  /* alpha * A[i][k] */
    vmovq   %xmm1, 16(%rsp)         /* store scalar */
    vbroadcastsd 16(%rsp), %ymm2    /* broadcast to all 4 lanes */

    /* Compute B address: B + k*nj*8 + j*8 */
    movq    %rdx, %rax
    imulq   %r13, %rax
    salq    $3, %rax
    addq    %r9, %rax
    leaq    (%rax, %r11, 8), %rsi

    /* acc += a * B[k][j..j+3] */
    vmovupd (%rsi), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    incq    %rdx
    jmp     .Lk_loop
.Lk_done:

    /* Store result back to C[j..j+3] */
    movq    %r15, %rax
    leaq    (%rax, %r11, 8), %rax
    vmovupd %ymm0, (%rax)

    addq    $4, %r11
    jmp     .Lj_loop

    /* Scalar remainder for columns: j, j+1, ... */
.Lj_scalar_start:
.Lj_scalar_loop:
    cmpq    %r13, %r11
    jge     .Lj_done

    /* Load C[i][j] and scale by beta */
    movq    %r15, %rax
    leaq    (%rax, %r11, 8), %rax
    vmovsd  (%rax), %xmm0
    vmovsd  8(%rsp), %xmm2
    vmulsd  %xmm2, %xmm0, %xmm0   /* C = beta * C */

    /* acc = 0 */
    vxorps  %xmm1, %xmm1, %xmm1

    /* k = 0 */
    xorl    %edx, %edx
.Lk_scalar_loop:
    cmpq    %r14, %rdx
    jge     .Lk_scalar_done

    /* a = alpha * A_row[k] */
    movq    %r10, %rax
    movsd   (%rax, %rdx, 8), %xmm3
    vmulsd  0(%rsp), %xmm3, %xmm3

    /* b = B + k*nj*8 + j*8 */
    movq    %rdx, %rax
    imulq   %r13, %rax
    salq    $3, %rax
    addq    %r9, %rax
    leaq    (%rax, %r11, 8), %rsi
    movsd   (%rsi), %xmm4

    /* acc += a * b */
    vmulsd  %xmm3, %xmm4, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1

    incq    %rdx
    jmp     .Lk_scalar_loop
.Lk_scalar_done:

    /* C = beta*C + alpha*acc */
    vaddsd  %xmm1, %xmm0, %xmm0

    /* Store */
    movq    %r15, %rax
    leaq    (%rax, %r11, 8), %rax
    vmovsd  %xmm0, (%rax)

    incq    %r11
    jmp     .Lj_scalar_loop
.Lj_done:

    incq    %rbx
    jmp     .Li_loop

.Lend:
    vzeroupper
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemm, .-gemm
