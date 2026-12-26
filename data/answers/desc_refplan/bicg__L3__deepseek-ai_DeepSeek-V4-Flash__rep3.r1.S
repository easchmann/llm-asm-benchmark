/* bicg.S - x86-64 AT&T syntax, System V ABI */

    .text
    .globl bicg
    .type bicg, @function

bicg:
    /* Load r pointer from stack (8(%rsp)) */
    movq    8(%rsp), %r10

    /* Save m in %r12 for later (callee-saved, we need it for stride) */
    movq    %rdi, %r12          /* r12 = m */
    shlq    $3, %r12            /* r12 = 8*m (stride per row in bytes) */

    /* Compute r11 = m & -4  (number of elements in vector loop) */
    movq    %rdi, %r11
    andq    $-4, %r11           /* r11 = m & ~3 */

    /* ------------------------------------------------------------------ */
    /* 1. Clear s[0..m-1] (s is output-only, must be zeroed)              */
    /* ------------------------------------------------------------------ */
    xorl    %eax, %eax                      /* j = 0 */
    testq   %r11, %r11
    jz      .Lclear_scalar_s

    /* Vector clear: 4 doubles per iteration */
.Lclear_vec_s:
    vxorps  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)            /* store zeros to s[j..j+3] */
    addq    $4, %rax
    cmpq    %r11, %rax
    jl      .Lclear_vec_s

.Lclear_scalar_s:
    cmpq    %rdi, %rax
    jge     .Lclear_done
.Lclear_scalar_loop:
    movsd   %xmm0, (%rcx,%rax,8)            /* s[j] = 0.0 */
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lclear_scalar_loop
.Lclear_done:

    /* ------------------------------------------------------------------ */
    /* 2. Main loop over n rows                                           */
    /* ------------------------------------------------------------------ */
    movq    %rsi, %rax          /* row counter = n */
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

    /* Vector part: for j < r11 */
    testq   %r11, %r11
    jz      .Lscalar_tail

.Lvec_loop:
    /* Load A[i][j..j+3] and p[j..j+3] */
    vmovupd (%rdx,%rcx,8), %ymm4    /* ymm4 = A[i][j..j+3] */
    vmovupd (%r9,%rcx,8), %ymm5     /* ymm5 = p[j..j+3] */

    /* Dot product accumulation for q */
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2     /* ymm2 += A[j..] * p[j..] */

    /* Update s[j..j+3] += A[j..] * r[i] */
    vmulpd  %ymm4, %ymm3, %ymm5
    vmovupd (%rcx,%rcx,8), %ymm6    /* load current s[j..j+3] */
    vaddpd  %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%rcx,8)    /* store back */

    addq    $4, %rcx
    cmpq    %r11, %rcx
    jl      .Lvec_loop

/* Scalar tail */
.Lscalar_tail:
    cmpq    %rdi, %rcx
    jge     .Lstore_q

.Lscalar_loop:
    /* Load A[i][j] */
    movsd   (%rdx,%rcx,8), %xmm0
    mulsd   (%r9,%rcx,8), %xmm0     /* A * p[j] */
    addsd   %xmm0, %xmm2            /* accumulate into ymm2 scalar part */

    /* s[j] += A[i][j] * r[i] */
    movsd   (%rdx,%rcx,8), %xmm0
    mulsd   %xmm3, %xmm0            /* A * r[i] */
    addsd   (%rcx,%rcx,8), %xmm0    /* + s[j] */
    movsd   %xmm0, (%rcx,%rcx,8)    /* store back */

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar_loop

/* Store q[i] = sum of dot product */
.Lstore_q:
    /* Reduce ymm2 to scalar (horizontal add) */
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8)

    /* Advance pointers: rowptr += 8*m, r++, q++, rowcounter-- */
    addq    %r12, %rdx          /* rowptr += 8*m (r12 = 8*m) */
    addq    $8, %r10            /* r++ */
    addq    $8, %r8             /* q++ */
    decq    %rax                /* rowCounter-- */
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret

.size bicg, .-bicg
.section .note.GNU-stack,"",@progbits
