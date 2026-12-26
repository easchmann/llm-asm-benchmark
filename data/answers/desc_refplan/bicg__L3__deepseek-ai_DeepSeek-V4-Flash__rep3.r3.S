/* bicg.S - x86-64 AT&T syntax, System V ABI */

    .text
    .globl bicg
    .type bicg, @function

bicg:
    /* Load r pointer from stack (8(%rsp)) */
    movq    8(%rsp), %r10

    /* Save original arguments in callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          /* r12 = m */
    movq    %rsi, %r13          /* r13 = n */
    movq    %rdx, %r14          /* r14 = A */
    movq    %rcx, %r15          /* r15 = s */
    movq    %r8, %rbx           /* rbx = q */
    movq    %r9, %rdx           /* rdx = p */

    /* Compute stride = 8*m */
    movq    %r12, %r11
    shlq    $3, %r11            /* r11 = 8*m (stride in bytes) */

    /* Compute r9 = m & -4  (number of elements in vector loop) */
    movq    %r12, %r9
    andq    $-4, %r9            /* r9 = m & ~3 */

    /* ------------------------------------------------------------------ */
    /* 1. Clear s[0..m-1] (s is output-only, must be zeroed)              */
    /* ------------------------------------------------------------------ */
    xorl    %eax, %eax                      /* j = 0 */
    testq   %r9, %r9
    jz      .Lclear_scalar_s

    /* Vector clear: 4 doubles per iteration */
    vxorps  %ymm0, %ymm0, %ymm0
.Lclear_vec_s:
    vmovupd %ymm0, (%r15,%rax,8)            /* store zeros to s[j..j+3] */
    addq    $4, %rax
    cmpq    %r9, %rax
    jl      .Lclear_vec_s

.Lclear_scalar_s:
    cmpq    %r12, %rax
    jge     .Lclear_done
.Lclear_scalar_loop:
    movsd   %xmm0, (%r15,%rax,8)            /* s[j] = 0.0 */
    incq    %rax
    cmpq    %r12, %rax
    jl      .Lclear_scalar_loop
.Lclear_done:

    /* ------------------------------------------------------------------ */
    /* 2. Main loop over n rows                                           */
    /* ------------------------------------------------------------------ */
    movq    %r13, %rax          /* row counter = n */
    xorl    %esi, %esi          /* row index i = 0 */

.Lrow_loop:
    testq   %rax, %rax
    jz      .Ldone

    /* Broadcast r[i] into %ymm3 */
    vbroadcastsd (%r10), %ymm3

    /* Zero accumulator for dot product with p */
    vxorpd  %ymm2, %ymm2, %ymm2

    /* j = 0 */
    xorl    %ecx, %ecx          /* column index in low 32 bits */

    /* Vector part: for j < r9 */
    testq   %r9, %r9
    jz      .Lscalar_tail

.Lvec_loop:
    /* Load A[i][j..j+3] and p[j..j+3] */
    vmovupd (%r14,%rcx,8), %ymm4    /* ymm4 = A[i][j..j+3] */
    vmovupd (%rdx,%rcx,8), %ymm5     /* ymm5 = p[j..j+3] */

    /* Dot product accumulation for q */
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2     /* ymm2 += A[j..] * p[j..] */

    /* Update s[j..j+3] += A[j..] * r[i] */
    vmulpd  %ymm4, %ymm3, %ymm5
    vmovupd (%r15,%rcx,8), %ymm6    /* load current s[j..j+3] */
    vaddpd  %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%r15,%rcx,8)    /* store back */

    addq    $4, %rcx
    cmpq    %r9, %rcx
    jl      .Lvec_loop

/* Scalar tail */
.Lscalar_tail:
    cmpq    %r12, %rcx
    jge     .Lstore_q

.Lscalar_loop:
    /* Compute term for q: A[i][j] * p[j] */
    movsd   (%r14,%rcx,8), %xmm0
    mulsd   (%rdx,%rcx,8), %xmm0     /* A * p[j] */
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm0, %xmm1, %xmm1      /* put scalar in xmm1 (lower 64 bits) */
    vaddpd  %ymm1, %ymm2, %ymm2      /* add to accumulator */

    /* Compute term for s: A[i][j] * r[i] */
    movsd   (%r14,%rcx,8), %xmm0
    mulsd   %xmm3, %xmm0            /* A * r[i] */
    addsd   (%r15,%rcx,8), %xmm0    /* + s[j] */
    movsd   %xmm0, (%r15,%rcx,8)    /* store back */

    incq    %rcx
    cmpq    %r12, %rcx
    jl      .Lscalar_loop

/* Store q[i] = sum of dot product */
.Lstore_q:
    /* Reduce ymm2 to scalar */
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm2     /* add upper and lower 128-bit halves */
    vhaddpd %xmm2, %xmm2, %xmm2     /* horizontal add of 2 doubles */
    vmovsd  %xmm2, (%rbx)           /* store low 64 bits as q[i] */

    /* Advance pointers: A += 8*m, r++, q++, rowcounter-- */
    addq    %r11, %r14          /* A += 8*m */
    addq    $8, %r10            /* r++ */
    addq    $8, %rbx            /* q++ */
    decq    %rax                /* rowCounter-- */
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size bicg, .-bicg
.section .note.GNU-stack,"",@progbits
