/*
 *  gemm:  C := alpha * (A * B) + beta * C
 *
 *  A : ni x nk  (row-major)
 *  B : nk x nj  (row-major)
 *  C : ni x nj  (row-major)   (read and written)
 *
 *  x86-64, System V AMD64 ABI, GNU assembler, AT&T syntax.
 *  Vector work: AVX/AVX2 256-bit (4 doubles), scalar tails: SSE2-meaning
 *  scalar doubles but always in VEX form (VMovsd / Vmulpd / Vaddsd).
 *
 *  Register map
 *  -----------
 *  rdi = i loop counter (rows left)          rsi = nj   (row stride/8)
 *  rdx = nk          (row stride/8 of A)     rcx = &C[i,0]
 *  r8  = &A[i,0]                             r9  = base of B (never moved)
 *  r10 = column index j                      r11 = k loop counter
 *  r14 = walking pointer into row of A       r15 = walking pointer into B
 *  rax = scratch / address of scalar C element
 *
 *  xmm0 = alpha, xmm1 = beta  ->  kept untouched for the scalar tail.
 *  Because ymm0/ymm1 alias xmm0/xmm1 they CANNOT be used as vector
 *  accumulators (this is the fix compared to the plan); the accumulators
 *  of a column block live in ymm3/ymm4 instead.
 *  ymm14 = alpha broadcast, ymm15 = beta broadcast
 *  ymm2  = broadcast of A[i,k], ymm5/ymm6 = temporaries,
 *  xmm2/xmm3 = scalar accumulator / temporaries.
 */

    .text
    .p2align 4
    .globl  gemm
    .type   gemm, @function

gemm:
    pushq   %r14
    pushq   %r15

    /* ymm14 = alpha x4 , ymm15 = beta x4  (AVX2 register-source broadcast) */
    vbroadcastsd %xmm0, %ymm14
    vbroadcastsd %xmm1, %ymm15

/* ------------------------------------------------------------------ */
    .p2align 4
.Lrow:                                  /* rdi = rows remaining           */
    xorl    %r10d, %r10d                /* j = 0                          */

.Lblk:
    movq    %rsi, %rax
    subq    %r10, %rax                  /* rax = nj - j (columns left)    */
    cmpq    $8, %rax
    jl      .Lblk4

    /* ---------------- 8 columns [j .. j+7] ------------------------- */
    vxorpd  %ymm3, %ymm3, %ymm3         /* acc0 = 0  (cols j .. j+3)     */
    vxorpd  %ymm4, %ymm4, %ymm4         /* acc1 = 0  (cols j+4 .. j+7)   */
    movq    %r8,    %r14                /* r14 = &A[i,0]                 */
    leaq    (%r9,%r10,8), %r15          /* r15 = &B[0,j] = B + 8*j       */
    movq    %rdx,   %r11                /* r11 = nk                      */

    .p2align 4
.Lk8:
    vbroadcastsd (%r14), %ymm2          /* ymm2 = A[i,k]                 */
    vmulpd  (%r15), %ymm2, %ymm5        /* A[i,k]*B[k, j .. j+3]         */
    vaddpd  %ymm5, %ymm3, %ymm3
    vmulpd  32(%r15), %ymm2, %ymm5      /* A[i,k]*B[k, j+4 .. j+7]       */
    vaddpd  %ymm5, %ymm4, %ymm4
    addq    $8,    %r14                 /* next column of A row          */
    leaq    (%r15,%rsi,8), %r15         /* next row of B  (+8*nj bytes)  */
    decq    %r11
    jnz     .Lk8

    /* C = beta*C + alpha*acc            (two 32-byte pieces)          */
    vmovupd (%rcx,%r10,8), %ymm6
    vmulpd  %ymm15, %ymm6, %ymm6        /* beta * C                     */
    vmulpd  %ymm14, %ymm3, %ymm5        /* alpha * acc0                 */
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%rcx,%r10,8)

    vmovupd 32(%rcx,%r10,8), %ymm6
    vmulpd  %ymm15, %ymm6, %ymm6
    vmulpd  %ymm14, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, 32(%rcx,%r10,8)

    addq    $8, %r10
    jmp     .Lblk

/* ---------------- 4 columns [j .. j+3] --------------------------- */
.Lblk4:
    cmpq    $4, %rax
    jl      .Lscal

    vxorpd  %ymm3, %ymm3, %ymm3
    movq    %r8,    %r14
    leaq    (%r9,%r10,8), %r15
    movq    %rdx,   %r11

    .p2align 4
.Lk4:
    vbroadcastsd (%r14), %ymm2
    vmulpd  (%r15), %ymm2, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    addq    $8,    %r14
    leaq    (%r15,%rsi,8), %r15
    decq    %r11
    jnz     .Lk4

    vmovupd (%rcx,%r10,8), %ymm6
    vmulpd  %ymm15, %ymm6, %ymm6
    vmulpd  %ymm14, %ymm3, %ymm5
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%rcx,%r10,8)

    addq    $4, %r10

/* ---------------- scalar tail: 0 .. 3 columns -------------------- */
.Lscal:
    cmpq    %rsi, %r10
    jge     .Lnextrow

    vxorps  %xmm2, %xmm2, %xmm2         /* sum = 0.0                    */
    movq    %r8,    %r14
    leaq    (%r9,%r10,8), %r15
    movq    %rdx,   %r11

    .p2align 4
.Lks:
    vmovsd  (%r14), %xmm3               /* A[i,k]                       */
    vmulsd  (%r15), %xmm3, %xmm3        /* A[i,k] * B[k,j]              */
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    $8,    %r14
    leaq    (%r15,%rsi,8), %r15         /* next row of B                */
    decq    %r11
    jnz     .Lks

    vmulsd  %xmm0, %xmm2, %xmm2         /* alpha * sum                  */
    leaq    (%rcx,%r10,8), %rax         /* &C[i,j]                      */
    vmovsd  (%rax), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3         /* beta * C[i,j]                */
    vaddsd  %xmm2, %xmm3, %xmm3         /* beta*C + alpha*sum           */
    vmovsd  %xmm3, (%rax)

    addq    $1, %r10
    jmp     .Lscal

/* ---------------- next row --------------------------------------- */
.Lnextrow:
    leaq    (%rcx,%rsi,8), %rcx         /* C row pointer += 8*nj        */
    leaq    (%r8,%rdx,8), %r8           /* A row pointer += 8*nk        */
    decq    %rdi
    jg      .Lrow

    vzeroupper
    popq    %r15
    popq    %r14
    ret

    .size   gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
