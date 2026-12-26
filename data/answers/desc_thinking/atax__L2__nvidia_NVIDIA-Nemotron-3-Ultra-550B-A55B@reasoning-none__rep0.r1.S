/*
 * atax - computes y = A^T * (A * x)
 * void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
 *
 * A: m x n matrix (row-major), x: n, y: n (output), tmp: m (scratch)
 */
    .section .text
    .balign 32
    .globl atax
    .type atax,@function

atax:
    /* System V AMD64: RDI=m, RSI=n, RDX=A, RCX=x, R8=y, R9=tmp */
    
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Assign to callee-saved for whole function */
    movq    %rdi, %r12        /* r12 = m */
    movq    %rsi, %r13        /* r13 = n */
    movq    %rdx, %r14        /* r14 = A (CONSTANT) */
    movq    %rcx, %r15        /* r15 = x (CONSTANT) */
    movq    %r8,  %rbx        /* rbx = y base (CONSTANT) */
    movq    %r9,  %rbp        /* rbp = tmp base (CONSTANT) */

    /* ==================== Phase 1: tmp = A * x ==================== */
    testq   %r12, %r12
    je      .Lphase2

    xorq    %rax, %rax                    /* i = 0 */
.Lp1_loop:
    /* Compute tmp[i] = dot(A[i,*], x) */
    movq    %rax, %rcx
    imulq   %r13, %rcx                    /* rcx = i*n */
    leaq    (%r14,%rcx,8), %rsi           /* rsi = &A[i*n] */
    movq    %r15, %rdi                    /* rdi = x */
    
    vxorpd  %ymm0, %ymm0, %ymm0           /* sum = 0 */
    movq    %r13, %rcx                    /* n */
    shrq    $2, %rcx                      /* n/4 */
    jz      .Lp1_scalar
    
.Lp1_vec:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rcx
    jnz     .Lp1_vec
    
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    
.Lp1_scalar:
    movq    %r13, %rcx
    andq    $3, %rcx                      /* n%4 */
    jz      .Lp1_store
.Lp1_scloop:
    vmovsd  (%rsi), %xmm1
    vmulsd  (%rdi), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lp1_scloop
    
.Lp1_store:
    vmovsd  %xmm0, (%rbp,%rax,8)          /* tmp[i] = sum */
    incq    %rax
    cmpq    %r12, %rax
    jne     .Lp1_loop

    /* ==================== Phase 2: y = A^T * tmp ==================== */
.Lphase2:
    /* Zero y[0..n-1] */
    testq   %r13, %r13
    je      .Ldone
    
    xorq    %rax, %rax                    /* j = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0
.Lzero_vec:
    cmpq    $4, %r13
    jb      .Lzero_scl
    vmovupd %ymm0, (%rbx,%rax,8)
    addq    $4, %rax
    subq    $4, %r13
    jmp     .Lzero_vec
.Lzero_scl:
    testq   %r13, %r13
    jz      .Lp2_outer
    vmovsd  %xmm0, (%rbx,%rax,8)
    addq    $1, %rax
    decq    %r13
    jmp     .Lzero_scl

.Lp2_outer:
    /* n is now 0, but we need original n. It's in rax (number of elements zeroed) */
    movq    %rax, %r13            /* r13 = n */
    xorq    %rax, %rax            /* i = 0 */
    
.Lp2_row:
    /* For row i: y[j] += A[i*n+j] * tmp[i] for all j */
    vmovsd  (%rbp,%rax,8), %xmm1      /* tmp[i] */
    vbroadcastsd %xmm1, %ymm1         /* broadcast to ymm1 */
    
    movq    %rax, %rcx
    imulq   %r13, %rcx                /* rcx = i*n */
    leaq    (%r14,%rcx,8), %rsi       /* rsi = &A[i*n] */
    movq    %rbx, %rdi                /* rdi = y base */
    
    movq    %r13, %rcx                /* n */
    shrq    $2, %rcx                  /* n/4 */
    jz      .Lp2_scalar
    
.Lp2_vec:
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rdi), %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rcx
    jnz     .Lp2_vec
    
.Lp2_scalar:
    movq    %r13, %rcx
    andq    $3, %rcx                  /* n%4 */
    jz      .Lp2_next
.Lp2_scloop:
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rdi), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lp2_scloop
    
.Lp2_next:
    incq    %rax
    cmpq    %r12, %rax
    jne     .Lp2_row

.Ldone:
    /* Restore callee-saved */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size atax, .-atax
