// x86-64 Assembly for void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
// System V AMD64 ABI: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp

    .text
    .globl atax
    .type atax, @function
atax:
    /* Prologue: Save caller-saved registers we need to preserve (none) or
       use stack for extra storage. We use callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Register Mapping */
    /* rbx = m */
    /* rbp = n */
    /* r12 = A */
    /* r13 = x */
    /* r14 = y */
    /* r15 = tmp */
    /* r10 = n * 8 (stride) */
    /* r11 = scratch */
    
    movq    %rdi, %rbx
    movq    %rsi, %rbp
    movq    %rdx, %r12
    movq    %rcx, %r13
    movq    %r8,  %r14
    movq    %r9,  %r15

    /* Precompute stride in bytes: n * 8 */
    movq    %rbp, %r10
    shlq    $3, %r10

    /* 1. Zero y (length n) */
    movq    %r14, %rdi      /* dest ptr */
    movq    %rbp, %rcx      /* count = n */
    xorpd   %xmm0, %xmm0
.zero_y_loop:
    movsd   %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rcx
    jnz     .zero_y_loop

    /* 2. Compute tmp = A * x (m rows) */
    movq    %r12, %rcx      /* rcx = A row ptr */
    movq    %r15, %rsi      /* rsi = tmp ptr */
    movq    %rbx, %rax      /* rax = m (loop count) */
    
.phase1_loop:
    /* Compute dot product of row in rcx and x vector */
    movq    %rcx, %rdi      /* rdi = A_row */
    movq    %r13, %r11      /* r11 = x */
    movq    %rbp, %rdx      /* rdx = n (inner count) */
    
    /* Use ymm for vector accumulation */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1

.p1_inner:
    cmpq    $8, %rdx
    jl      .p1_tail

    vmovupd (%r11), %ymm2    /* x */
    vmovupd 32(%r11), %ymm3
    vmovupd (%rdi), %ymm4    /* A */
    vmovupd 32(%rdi), %ymm5
    
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    
    addq    $64, %r11
    addq    $64, %rdi
    subq    $8, %rdx
    jmp     .p1_inner

.p1_tail:
    testq   %rdx, %rdx
    jz      .p1_done
.p1_tail_loop:
    vmovsd  (%r11), %xmm2
    vmovsd  (%rdi), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $8, %r11
    addq    $8, %rdi
    decq    %rdx
    jnz     .p1_tail_loop

.p1_done:
    /* Sum accumulators */
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)    /* Store to tmp */

    addq    $8, %rsi        /* Next tmp */
    addq    %r10, %rcx      /* Next A row (stride = n*8) */
    
    decq    %rax
    jnz     .phase1_loop

    /* 3. Compute y = A^T * tmp (n columns) */
    movq    %r12, %rcx      /* rcx = A col ptr */
    movq    %r14, %rsi      /* rsi = y ptr */
    movq    %rbp, %rax      /* rax = n (loop count) */
    movq    %r15, %r11      /* r11 = tmp base */
    
.phase2_loop:
    /* Compute dot product of col in rcx and tmp vector */
    movq    %rcx, %rdi      /* rdi = A_col */
    movq    %r11, %rdx      /* rdx = tmp (count = m) */
    movq    %rbx, %r12      /* r12 = m (inner count) */
    
    /* Scalar loop for column dot product (strided access) */
    /* This is safe and simple. Column access is O(m) cache misses anyway. */
    vxorpd  %xmm0, %xmm0, %xmm0
.p2_inner:
    vmovsd  (%rdi), %xmm2    /* A[i, j] */
    vmovsd  (%rdx), %xmm4    /* tmp[i] */
    vmulsd  %xmm2, %xmm4, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    
    addq    $8, %rdx        /* Next tmp */
    addq    %r10, %rdi      /* Next A row (stride = n*8) */
    
    decq    %r12
    jnz     .p2_inner
    
    vmovsd  %xmm0, (%rsi)    /* y[j] = sum */

    addq    $8, %rsi        /* Next y */
    addq    $8, %rcx        /* Next A col */
    
    decq    %rax
    jnz     .phase2_loop

    /* Epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
