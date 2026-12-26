    .text
    .globl mm2
    .type mm2, @function

/* void mm2(long ni, long nj, long nk, long nl,
            double alpha, double beta,
            double *tmp, const double *A, const double *B,
            const double *C, double *D)

   rdi=ni  rsi=nj  rdx=nk  rcx=nl
   xmm0=alpha  xmm1=beta
   r8=tmp  r9=A
   16(%rbp)=B  24(%rbp)=C  32(%rbp)=D   (after push %rbp; mov %rsp,%rbp)
*/

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp

    movq    %r8,  -56(%rbp)         /* save tmp   */
    movq    16(%rbp), %r10          /* B */
    movq    24(%rbp), %r11          /* C */
    movq    32(%rbp), %rbx          /* D */

    vbroadcastsd %xmm0, %ymm14      /* alpha */
    vbroadcastsd %xmm1, %ymm15      /* beta  */

/* ======================= Phase 1: tmp = alpha*A*B ======================= */

    xorq    %r12, %r12              /* i = 0            */
    movq    %r8,  %r13              /* &tmp[i*nj]       */
    movq    %r9,  %r14              /* &A[i*nk]         */

.L1_i:
    cmpq    %rdi, %r12
    jge     .L1_i_end

    /* ---- zero tmp row (nj doubles) ---- */
    vxorpd  %xmm12, %xmm12, %xmm12
    vxorpd  %ymm13, %ymm13, %ymm13
    xorq    %rax, %rax
    movq    %rsi, %r15
    andq    $-4, %r15
.L1_z4:
    cmpq    %r15, %rax
    jge     .L1_z4_end
    vmovupd %ymm13, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L1_z4
.L1_z4_end:
.L1_z1:
    cmpq    %rsi, %rax
    jge     .L1_z_end
    vmovsd  %xmm12, (%r13,%rax,8)
    addq    $1, %rax
    jmp     .L1_z1
.L1_z_end:

    /* ---- k loop ---- */
    xorq    %r15, %r15              /* k = 0        */
    movq    %r10, %r9               /* &B[k*nj]     */
.L1_k:
    cmpq    %rdx, %r15
    jge     .L1_k_end

    vbroadcastsd (%r14,%r15,8), %ymm0
    vmulpd  %ymm14, %ymm0, %ymm0    /* alpha*A[i][k] broadcast */
    vmovapd %xmm0, %xmm11           /* scalar copy for tail    */

    xorq    %rax, %rax
    movq    %rsi, %r8
    andq    $-16, %r8
.L1_j16:
    cmpq    %r8, %rax
    jge     .L1_j16_end
    vmovupd   (%r9,%rax,8), %ymm2
    vmovupd 32(%r9,%rax,8), %ymm3
    vmovupd 64(%r9,%rax,8), %ymm4
    vmovupd 96(%r9,%rax,8), %ymm5
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm0, %ymm3, %ymm3
    vmulpd  %ymm0, %ymm4, %ymm4
    vmulpd  %ymm0, %ymm5, %ymm5
    vaddpd    (%r13,%rax,8), %ymm2, %ymm2
    vaddpd  32(%r13,%rax,8), %ymm3, %ymm3
    vaddpd  64(%r13,%rax,8), %ymm4, %ymm4
    vaddpd  96(%r13,%rax,8), %ymm5, %ymm5
    vmovupd %ymm2,   (%r13,%rax,8)
    vmovupd %ymm3, 32(%r13,%rax,8)
    vmovupd %ymm4, 64(%r13,%rax,8)
    vmovupd %ymm5, 96(%r13,%rax,8)
    addq    $16, %rax
    jmp     .L1_j16
.L1_j16_end:

    movq    %rsi, %r8
    andq    $-4, %r8
.L1_j4:
    cmpq    %r8, %rax
    jge     .L1_j4_end
    vmovupd (%r9,%rax,8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  (%r13,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L1_j4
.L1_j4_end:
.L1_j1:
    cmpq    %rsi, %rax
    jge     .L1_j1_end
    vmovsd  (%r9,%rax,8), %xmm2
    vmulsd  %xmm11, %xmm2, %xmm2
    vaddsd  (%r13,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    addq    $1, %rax
    jmp     .L1_j1
.L1_j1_end:

    leaq    (%r9,%rsi,8), %r9       /* B += nj  */
    addq    $1, %r15
    jmp     .L1_k
.L1_k_end:

    leaq    (%r13,%rsi,8), %r13     /* tmp += nj */
    leaq    (%r14,%rdx,8), %r14     /* A   += nk */
    addq    $1, %r12
    jmp     .L1_i
.L1_i_end:

/* ==================== Phase 2: D = beta*D + tmp*C ==================== */

    movq    -56(%rbp), %r13         /* &tmp[0]   */
    movq    %rbx, %r14              /* &D[0]     */
    xorq    %r12, %r12              /* i = 0     */

.L2_i:
    cmpq    %rdi, %r12
    jge     .L2_i_end

    /* ---- D row *= beta ---- */
    xorq    %rax, %rax
    movq    %rcx, %r15
    andq    $-4, %r15
.L2_s4:
    cmpq    %r15, %rax
    jge     .L2_s4_end
    vmovupd (%r14,%rax,8), %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .L2_s4
.L2_s4_end:
.L2_s1:
    cmpq    %rcx, %rax
    jge     .L2_s_end
    vmovsd  (%r14,%rax,8), %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vmovsd  %xmm2, (%r14,%rax,8)
    addq    $1, %rax
    jmp     .L2_s1
.L2_s_end:

    /* ---- k loop over nj ---- */
    xorq    %r15, %r15
    movq    %r11, %r9               /* &C[k*nl] */
.L2_k:
    cmpq    %rsi, %r15
    jge     .L2_k_end

    vbroadcastsd (%r13,%r15,8), %ymm0
    vmovapd %xmm0, %xmm11

    xorq    %rax, %rax
    movq    %rcx, %r8
    andq    $-16, %r8
.L2_j16:
    cmpq    %r8, %rax
    jge     .L2_j16_end
    vmovupd   (%r9,%rax,8), %ymm2
    vmovupd 32(%r9,%rax,8), %ymm3
    vmovupd 64(%r9,%rax,8), %ymm4
    vmovupd 96(%r9,%rax,8), %ymm5
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm0, %ymm3, %ymm3
    vmulpd  %ymm0, %ymm4, %ymm4
    vmulpd  %ymm0, %ymm5, %ymm5
    vaddpd    (%r14,%rax,8), %ymm2, %ymm2
    vaddpd  32(%r14,%rax,8), %ymm3, %ymm3
    vaddpd  64(%r14,%rax,8), %ymm4, %ymm4
    vaddpd  96(%r14,%rax,8), %ymm5, %ymm5
    vmovupd %ymm2,   (%r14,%rax,8)
    vmovupd %ymm3, 32(%r14,%rax,8)
    vmovupd %ymm4, 64(%r14,%rax,8)
    vmovupd %ymm5, 96(%r14,%rax,8)
    addq    $16, %rax
    jmp     .L2_j16
.L2_j16_end:

    movq    %rcx, %r8
    andq    $-4, %r8
.L2_j4:
    cmpq    %r8, %rax
    jge     .L2_j4_end
    vmovupd (%r9,%rax,8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  (%r14,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .L2_j4
.L2_j4_end:
.L2_j1:
    cmpq    %rcx, %rax
    jge     .L2_j1_end
    vmovsd  (%r9,%rax,8), %xmm2
    vmulsd  %xmm11, %xmm2, %xmm2
    vaddsd  (%r14,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r14,%rax,8)
    addq    $1, %rax
    jmp     .L2_j1
.L2_j1_end:

    leaq    (%r9,%rcx,8), %r9       /* C += nl */
    addq    $1, %r15
    jmp     .L2_k
.L2_k_end:

    leaq    (%r13,%rsi,8), %r13     /* tmp += nj */
    leaq    (%r14,%rcx,8), %r14     /* D   += nl */
    addq    $1, %r12
    jmp     .L2_i
.L2_i_end:

    vzeroupper
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
