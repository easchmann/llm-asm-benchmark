/*  mm2(ni, nj, nk, nl, alpha, beta, tmp, A, B, C, D)
 *
 *      tmp = alpha * (A * B)         (ni x nk) * (nk x nj)
 *      D   = beta  * D  + tmp * C    (ni x nj) * (nj x nl)
 *
 * All matrices are row-major.  pc, no calls, AVX2 only.
 *
 * Register map
 *   rdi = ni        rsi = nj        rdx = nk (p1) / i counter (p2)   rbp = nl
 *   r8  = tmp base  r9  = A row cursor        rbx = B (p1) / C (p2)
 *   r12 = nj*8 in p1 / nl*8 in p2 (row stride of B resp. C)
 *   r13 = col cursor in B (p1) / in C (p2)
 *   r14 = i counter (p1) / tmp row pointer (p2)
 *   r15 = tmp cursor (p1) / D cursor (p2)
 *   r10,r11 = inner element cursors   rcx = inner counter   rax = chunk/end counter
 *
 * 16 doubles (4 x ymm) are processed per chunk; the remaining
 * 0..15 elements of a row are done with a scalar loop.
 */

    .text
    .globl  mm2
    .type   mm2, @function
mm2:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    /* stack arguments moved by 48 bytes: B = [rsp+56], C = [rsp+64], D = [rsp+72] */

    movq    %rcx, %rbp              /* rbp = nl, saved for phase 2          */
    movq    %rsi, %r12
    shlq    $3, %r12                /* r12 = nj*8 (row stride of B and tmp) */

/* ======================  phase 1 : tmp = alpha * A*B  ===================== */

    vbroadcastsd %xmm0, %ymm12      /* ymm12 = alpha                        */
    movq    56(%rsp), %rbx          /* rbx  = B                             */
    movq    %r8,  %r15              /* r15  = tmp cursor                    */
    movq    %rdi, %r14              /* r14  = i counter                     */

.Li1:
    movq    %rbx, %r13              /* r13 = column cursor inside a row of B*/
    movq    %rsi, %rax
    shrq    $4, %rax                /* number of 16-wide column chunks      */
    testq   %rax, %rax
    je      .Lt1

    .p2align 4
.Lc1:
    vxorpd  %ymm2, %ymm2, %ymm2     /* 4 accumulators for 16 columns        */
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    movq    %r9,  %r10              /* A[i][0]                              */
    movq    %r13, %r11              /* B[0][col]                            */
    movq    %rdx, %rcx              /* nk steps                             */

    .p2align 4
.Lk1:
    vbroadcastsd (%r10), %ymm13     /* ymm13 = A[i][k]                      */
    vmulpd  (%r11),    %ymm13, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    vmulpd  32(%r11),  %ymm13, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3
    vmulpd  64(%r11),  %ymm13, %ymm8
    vaddpd  %ymm8, %ymm4, %ymm4
    vmulpd  96(%r11),  %ymm13, %ymm9
    vaddpd  %ymm9, %ymm5, %ymm5
    addq    $8, %r10                /* next k element of A                  */
    addq    %r12, %r11              /* next row of B                        */
    decq    %rcx
    jnz     .Lk1

    vmulpd  %ymm12, %ymm2, %ymm2    /* scale the product by alpha           */
    vmulpd  %ymm12, %ymm3, %ymm3
    vmulpd  %ymm12, %ymm4, %ymm4
    vmulpd  %ymm12, %ymm5, %ymm5
    vmovupd %ymm2,   (%r15)         /* store tmp[i][col..col+15]            */
    vmovupd %ymm3,  32(%r15)
    vmovupd %ymm4,  64(%r15)
    vmovupd %ymm5,  96(%r15)
    addq    $128, %r15
    addq    $128, %r13
    decq    %rax
    jnz     .Lc1

.Lt1:                               /* remaining nj%16 columns, scalar      */
    movq    %rsi, %rax
    andq    $15, %rax
    testq   %rax, %rax
    je      .Ln1
.Ltc1:
    xorpd   %xmm6, %xmm6            /* s = 0                                */
    movq    %r9,  %r10
    movq    %r13, %r11
    movq    %rdx, %rcx
.Lkt1:
    movsd   (%r10), %xmm7           /* s += A[i][k] * B[k][col]             */
    mulsd   (%r11), %xmm7
    addsd   %xmm7, %xmm6
    addq    $8, %r10
    addq    %r12, %r11
    decq    %rcx
    jnz     .Lkt1
    mulsd   %xmm12, %xmm6           /* low lane of ymm12 holds alpha        */
    movsd   %xmm6, (%r15)
    addq    $8, %r15
    addq    $8, %r13
    decq    %rax
    jnz     .Ltc1
.Ln1:
    leaq    (%r9,%rdx,8), %r9       /* A row cursor += nk*8                 */
    decq    %r14
    jnz     .Li1

/* ======================  phase 2 : D = beta*D + tmp*C  =================== */

    vbroadcastsd %xmm1, %ymm12      /* ymm12 = beta                         */
    movq    64(%rsp), %rbx          /* rbx  = C                             */
    movq    72(%rsp), %r15          /* r15  = D cursor                      */
    movq    %r8,  %r14              /* r14  = tmp row pointer               */
    movq    %rdi, %rdx              /* rdx  = i counter                     */
    movq    %rbp, %r12
    shlq    $3, %r12                /* r12  = nl*8 (row stride of C)        */

.Li2:
    movq    %rbx, %r13              /* column cursor inside a row of C      */
    movq    %rbp, %rax
    shrq    $4, %rax                /* number of 16-wide column chunks      */
    testq   %rax, %rax
    je      .Lt2

    .p2align 4
.Lc2:
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    movq    %r14, %r10              /* tmp[i][0]                            */
    movq    %r13, %r11              /* C[0][col]                            */
    movq    %rsi, %rcx              /* nj steps                             */

    .p2align 4
.Lj2:
    vbroadcastsd (%r10), %ymm13     /* ymm13 = tmp[i][j]                    */
    vmulpd  (%r11),    %ymm13, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    vmulpd  32(%r11),  %ymm13, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3
    vmulpd  64(%r11),  %ymm13, %ymm8
    vaddpd  %ymm8, %ymm4, %ymm4
    vmulpd  96(%r11),  %ymm13, %ymm9
    vaddpd  %ymm9, %ymm5, %ymm5
    addq    $8, %r10                /* next j element of tmp[i]             */
    addq    %r12, %r11              /* next row of C                        */
    decq    %rcx
    jnz     .Lj2

    vmulpd  (%r15),    %ymm12, %ymm6 /* ymm2..5 = beta*D + product          */
    vaddpd  %ymm6, %ymm2, %ymm2
    vmulpd  32(%r15),  %ymm12, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3
    vmulpd  64(%r15),  %ymm12, %ymm8
    vaddpd  %ymm8, %ymm4, %ymm4
    vmulpd  96(%r15),  %ymm12, %ymm9
    vaddpd  %ymm9, %ymm5, %ymm5
    vmovupd %ymm2,   (%r15)          /* store D[i][col..col+15]             */
    vmovupd %ymm3,  32(%r15)
    vmovupd %ymm4,  64(%r15)
    vmovupd %ymm5,  96(%r15)
    addq    $128, %r15
    addq    $128, %r13
    decq    %rax
    jnz     .Lc2

.Lt2:                                /* remaining nl%16 columns, scalar     */
    movq    %rbp, %rax
    andq    $15, %rax
    testq   %rax, %rax
    je      .Ln2
.Ltc2:
    xorpd   %xmm6, %xmm6             /* s = 0                               */
    movq    %r14, %r10
    movq    %r13, %r11
    movq    %rsi, %rcx
.Ljt2:
    movsd   (%r10), %xmm7            /* s += tmp[i][j] * C[j][col]          */
    mulsd   (%r11), %xmm7
    addsd   %xmm7, %xmm6
    addq    $8, %r10
    addq    %r12, %r11
    decq    %rcx
    jnz     .Ljt2
    movsd   (%r15), %xmm7            /* D = beta*D + s                      */
    mulsd   %xmm12, %xmm7
    addsd   %xmm6, %xmm7
    movsd   %xmm7, (%r15)
    addq    $8, %r15
    addq    $8, %r13
    decq    %rax
    jnz     .Ltc2
.Ln2:
    leaq    (%r14,%rsi,8), %r14      /* tmp row cursor += nj*8              */
    leaq    (%r15,%rbp,8), %r15      /* D row cursor += nl*8                */
    decq    %rdx
    jnz     .Li2

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
