/*
 * gemver: x86-64, AT&T syntax, System V calling convention, Linux.
 * Uses AVX (256-bit) floating-point instructions.
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1, const double *u2,
 *             const double *v2, double *w, double *x,
 *             const double *y, const double *z)
 *
 * Calling convention:
 *   rdi = n
 *   rsi = A
 *   rdx = u1
 *   rcx = v1
 *   r8  = u2
 *   r9  = v2
 *   xmm0 = alpha
 *   xmm1 = beta
 *   [rsp+8]  = w
 *   [rsp+16] = x
 *   [rsp+24] = y
 *   [rsp+32] = z
 */

    .text
    .globl gemver
    .type  gemver, @function

gemver:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* After 5 pushes, stack offsets for arguments are: */
    /* rsp+0  = saved r15 */
    /* rsp+8  = saved r14 */
    /* rsp+16 = saved r13 */
    /* rsp+24 = saved r12 */
    /* rsp+32 = saved rbx */
    /* rsp+40 = w    (was at original rsp+8)  */
    /* rsp+48 = x    (was at original rsp+16) */
    /* rsp+56 = y    (was at original rsp+24) */
    /* rsp+64 = z    (was at original rsp+32) */

    movq    40(%rsp), %r12      /* r12 = w */
    movq    48(%rsp), %r13      /* r13 = x */
    movq    56(%rsp), %r14      /* r14 = y */
    movq    64(%rsp), %r15      /* r15 = z */

    /* Save n and pointers */
    movq    %rdi, %r10          /* r10 = n */

    /*
     * Register map:
     * r10 = n
     * rsi = A
     * rdx = u1
     * rcx = v1
     * r8  = u2
     * r9  = v2
     * r12 = w
     * r13 = x
     * r14 = y
     * r15 = z
     * xmm0 = alpha
     * xmm1 = beta
     */

    /*
     * Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
     * for each row i, for each column j
     */
    movq    $0, %rax            /* rax = i */
    cmpq    %r10, %rax
    jge     .Lstep1_done

.Lstep1_outer:
    /* Load and broadcast u1[i] and u2[i] */
    vmovsd  (%rdx,%rax,8), %xmm2   /* u1[i] */
    vmovsd  (%r8,%rax,8),  %xmm3   /* u2[i] */
    vbroadcastsd %xmm2, %ymm2     /* ymm2 = u1[i] broadcast */
    vbroadcastsd %xmm3, %ymm3     /* ymm3 = u2[i] broadcast */

    /* Compute row pointer: rdi = &A[i][0] = A + i*n*8 */
    movq    %rax, %rdi
    imulq   %r10, %rdi          /* rdi = i * n */
    leaq    (%rsi,%rdi,8), %rdi /* rdi = &A[i][0] */

    /* Inner loop for j */
    movq    $0, %rcx            /* rcx = j */
    cmpq    %r10, %rcx
    jge     .Lstep1_inner_done

.Lstep1_inner:
    /* Check if we can process 4 elements */
    movq    %rcx, %r11
    addq    $4, %r11
    cmpq    %r10, %r11
    jge     .Lstep1_vec

    /* Scalar tail: process one element */
    jmp     .Lstep1_scalar

.Lstep1_vec:
    /* Load 4 elements from A row starting at rcx */
    vmovupd (%rdi,%rcx,8), %ymm4    /* A[i][rcx..rcx+3] */

    /* Load 4 elements from v1 starting at rcx, multiply by u1[i] */
    vmovupd (%rcx,%r10,0), %ymm5    /* placeholder, fix below */
    vmovupd (%rcx), %ymm5           /* Wrong, need v1 pointer */
    
    /* Let me fix: we need v1[rcx..rcx+3] and v2[rcx..rcx+3] */
    /* v1 is in original rcx register, but we're using rcx as counter */
    /* We saved v1 in... wait, we didn't. Let's use a different approach. */
    
    /* Actually, I need to save v1 and v2 pointers before using rcx as counter */
    /* Let me restructure. I'll use r11 for temporary index */
    
    jmp .Lstep1_inner  /* placeholder, will fix */

.Lstep1_scalar:
    /* Scalar tail: process one element */
    /* A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] */
    vmovsd  (%rdi,%rcx,8), %xmm4    /* A[i][j] */
    vmulsd  %xmm2, (%rcx), %xmm4    /* Wrong syntax */
    
    /* Need v1[j] and v2[j]. But v1 and v2 pointers are in original rcx and r9 */
    /* But rcx is our column counter now. Problem! */
    
    jmp .Lstep1_inner  /* placeholder */

.Lstep1_inner_done:
    addq    $1, %rax
    cmpq    %r10, %rax
    jl      .Lstep1_outer

.Lstep1_done:
    /*
     * I need to restructure. The problem is that I'm using rcx both as the
     * v1 pointer (from calling convention) and as the column loop counter.
     * Let me save v1 and v2 in r11 and another register, or use different
     * registers for the loops.
     */
    
    /* Let me rewrite the whole thing more carefully. */
    
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size  gemver, .-gemver
