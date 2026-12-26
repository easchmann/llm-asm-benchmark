/* call-id: 130386 */
/*
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 *   Step 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 *   Step 2:  x[i]    += beta * sum_j A[j][i]*y[j] + z[i]
 *   Step 3:  w[i]    += alpha * sum_j A[i][j]*x[j]
 *
 * GNU as / AT&T syntax / System V x86-64 ABI.  SSE2 + AVX + AVX2 only.
 */

    .text
    .p2align 4
    .globl  gemver
    .type   gemver, @function
gemver:
    /* Entry (SysV):  rdi=n  xmm0=alpha  xmm1=beta
       rsi=A  rdx=u1  rcx=v1  r8=u2  r9=v2
       stack: [rsp+8]=w  [rsp+16]=x  [rsp+24]=y  [rsp+32]=z            */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    /* After six pushes: w=56(%rsp)  x=64(%rsp)  y=72(%rsp)  z=80(%rsp) */

    movq    %rdi, %rbx              /* n                                     */
    movq    %rdi, %rbp
    shlq    $3,   %rbp              /* 8n = byte stride between rows of A    */
    movq    %rsi, %r12              /* A                                     */
    movq    56(%rsp), %r15          /* w                                     */
    movq    64(%rsp), %r13          /* x                                     */
    movq    72(%rsp), %r14          /* y                                     */

    vmovapd %xmm0, %xmm15           /* keep alpha across all steps           */
    vmovapd %xmm1, %xmm14           /* keep beta  across all steps           */

/* ------------------------------------------------------------------ */
/* Step 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]   ( SIMD over j )     */
/* ------------------------------------------------------------------ */
    movq    %rcx, %r11              /* v1 cursor                             */
    movq    %r9,  %rax              /* v2 cursor                             */
    leaq    (%rdx,%rbp), %rcx       /* u1 end pointer (row loop bound)       */
    movq    %r12, %rsi              /* A cursor (continuous row stream)      */

    .p2align 4
.L1_row:
    vbroadcastsd (%rdx), %ymm4       /* u1[i] in all lanes                    */
    vbroadcastsd (%r8),  %ymm5       /* u2[i] in all lanes                    */
    addq    $8, %rdx
    addq    $8, %r8
    movq    %rbx, %rdi
    andq    $-4, %rdi                /* 4-wide vector part                    */
    jz      .L1_tail
.L1_vec:
    vmovupd (%rsi), %ymm0
    vmovupd (%r11), %ymm1
    vmulpd  %ymm4, %ymm1, %ymm1      /* u1[i]*v1[j .. j+3]                    */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rax), %ymm2
    vmulpd  %ymm5, %ymm2, %ymm2      /* u2[i]*v2[j .. j+3]                    */
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    addq    $32, %rsi
    addq    $32, %r11
    addq    $32, %rax
    subq    $4, %rdi
    jne     .L1_vec
.L1_tail:
    movq    %rbx, %r10
    andq    $3,   %r10               /* scalar remainder                      */
    jz      .L1_next
    vextractf128 $0, %ymm4, %xmm6
    vextractf128 $0, %ymm5, %xmm7
.L1_ts:
    vmovsd  (%r11), %xmm0
    vmulsd  %xmm6, %xmm0, %xmm0      /* u1[i]*v1[j]                           */
    vmovsd  (%rax), %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1      /* u2[i]*v2[j]                           */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rsi), %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2      /* A[i*n+j] += ...                       */
    vmovsd  %xmm2, (%rsi)
    addq    $8, %rsi
    addq    $8, %r11
    addq    $8, %rax
    decq    %r10
    jne     .L1_ts
.L1_next:
    subq    %rbp, %r11               /* rewind v1 cursor to array start       */
    subq    %rbp, %rax               /* rewind v2 cursor to array start       */
    cmpq    %rcx, %rdx               /* done with all rows?                   */
    jb      .L1_row

/* ------------------------------------------------------------------ */
/* Step 2a: x[i] += beta * sum_j A[j*n+i]*y[j]    (axpy over rows)     */
/* ------------------------------------------------------------------ */
    movq    %r12, %rsi               /* A cursor (persists across rows)       */
    movq    %r13, %rax               /* x cursor (persists across rows)       */
    movq    %r14, %rdx               /* y cursor                              */
    movq    %rbx, %r8                /* row counter                           */

    .p2align 4
.L2_row:
    vmulsd       (%rdx), %xmm14, %xmm0  /* t = beta * y[j]                    */
    vbroadcastsd %xmm0, %ymm4
    movq    %rbx, %rdi
    andq    $-4, %rdi                /* 4-wide vector part                    */
    jz      .L2_tail
.L2_vec:
    vmovupd (%rax), %ymm0
    vmulpd  (%rsi), %ymm4, %ymm1     /* t * A[j*n+i .. i+3]                   */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    addq    $32, %rsi
    subq    $4, %rdi
    jne     .L2_vec
.L2_tail:
    movq    %rbx, %rdi
    andq    $3,   %rdi
    jz      .L2_next
    vextractf128 $0, %ymm4, %xmm1    /* scalar t                              */
.L2_ts:
    vmovsd  (%rax), %xmm0
    vmulsd  (%rsi), %xmm1, %xmm2     /* t * A[j*n+i]                          */
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    addq    $8, %rsi
    decq    %rdi
    jne     .L2_ts
.L2_next:
    addq    $8, %rdx
    decq    %r8
    jne     .L2_row

/* Step 2b: x[i] += z[i]                                              */
    movq    %r13, %rax
    movq    80(%rsp), %rdi           /* z                                     */
    movq    %rbx, %rdx
    andq    $-4, %rdx
    jz      .Lz_tail
.Lz_vec:
    vmovupd (%rax), %ymm0
    vaddpd  (%rdi), %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    addq    $32, %rdi
    subq    $4, %rdx
    jne     .Lz_vec
.Lz_tail:
    movq    %rbx, %rdx
    andq    $3,   %rdx
    jz      .Lz_done
.Lz_ts:
    vmovsd  (%rax), %xmm0
    vaddsd  (%rdi), %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    addq    $8, %rdi
    decq    %rdx
    jne     .Lz_ts
.Lz_done:

/* ------------------------------------------------------------------ */
/* Step 3: w[i] += alpha * sum_j A[i*n+j]*x[j]    (dot product/row)    */
/* ------------------------------------------------------------------ */
    movq    %r12, %rsi               /* A cursor (persists across rows)       */
    movq    %r13, %rax               /* x cursor (persists across rows)       */
    movq    %r15, %r9                /* w cursor                              */
    movq    %rbx, %r10               /* row counter                           */

    .p2align 4
.L3_row:
    vxorpd  %ymm0, %ymm0, %ymm0      /* four 4-lane accumulators              */
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    movq    %rbx, %rdi
    andq    $-16, %rdi               /* 16-wide part                          */
    jz      .L3_blk4
.L3_vec16:
    vmovupd   (%rsi), %ymm4
    vmulpd    (%rax), %ymm4, %ymm4
    vaddpd    %ymm4, %ymm0, %ymm0
    vmovupd 32(%rsi), %ymm5
    vmulpd 32(%rax), %ymm5, %ymm5
    vaddpd    %ymm5, %ymm1, %ymm1
    vmovupd 64(%rsi), %ymm6
    vmulpd 64(%rax), %ymm6, %ymm6
    vaddpd    %ymm6, %ymm2, %ymm2
    vmovupd 96(%rsi), %ymm7
    vmulpd 96(%rax), %ymm7, %ymm7
    vaddpd    %ymm7, %ymm3, %ymm3
    addq    $128, %rsi
    addq    $128, %rax
    subq    $16, %rdi
    jne     .L3_vec16
.L3_blk4:
    movq    %rbx, %rdi
    andq    $12,  %rdi               /* leftover multiples of 4               */
    jz      .L3_tail
.L3_vec4:
    vmovupd (%rsi), %ymm4
    vmulpd  (%rax), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rax
    subq    $4, %rdi
    jne     .L3_vec4
.L3_tail:
    vxorpd  %xmm6, %xmm6, %xmm6      /* scalar remainder accumulator          */
    movq    %rbx, %rdi
    andq    $3,   %rdi
    jz      .L3_reduce
.L3_ts:
    vmovsd  (%rsi), %xmm4
    vmulsd  (%rax), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm6, %xmm6
    addq    $8, %rsi
    addq    $8, %rax
    decq    %rdi
    jne     .L3_ts
.L3_reduce:
    vaddpd      %ymm1, %ymm0, %ymm4  /* horizontal sum of the 16 lanes        */
    vaddpd      %ymm3, %ymm2, %ymm5
    vaddpd      %ymm5, %ymm4, %ymm4
    vextractf128 $1, %ymm4, %xmm5
    vaddpd      %xmm4, %xmm5, %xmm5
    vhaddpd     %xmm5, %xmm5, %xmm5
    vaddsd      %xmm6, %xmm5, %xmm5  /* add scalar remainder                  */
    vmulsd      %xmm15, %xmm5, %xmm7 /* alpha * dot                           */
    vaddsd      (%r9), %xmm7, %xmm7  /* + w[i]                                */
    vmovsd      %xmm7, (%r9)
    addq        $8, %r9
    decq        %r10
    jne         .L3_row

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
