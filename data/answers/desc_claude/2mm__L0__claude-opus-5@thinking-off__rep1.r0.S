    .text
    .globl mm2
    .type mm2, @function

/* void mm2(long ni, long nj, long nk, long nl,
            double alpha, double beta,
            double *tmp, const double *A, const double *B,
            const double *C, double *D)

   rdi=ni  rsi=nj  rdx=nk  rcx=nl
   xmm0=alpha  xmm1=beta
   r8=tmp  r9=A  16(%rbp)=B  24(%rbp)=C  32(%rbp)=D
*/

mm2:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm14          /* alpha, 4x */
    vbroadcastsd %xmm1, %ymm13          /* beta,  4x */

    mov     16(%rbp), %r10              /* B */

/* ======================= Phase 1: tmp = alpha*A*B ======================= */
    test    %rsi, %rsi
    jle     .Lphase2                    /* nj <= 0 -> nothing in tmp to build */

    mov     %rsi, %rbx
    and     $-4, %rbx                   /* nj4 = nj & ~3 */

    xor     %r12, %r12                  /* i = 0 */
    mov     %r8,  %r13                  /* tmp row ptr */
    mov     %r9,  %r14                  /* A   row ptr */

.Lp1_i:
    /* ---- tmp row = 0 ---- */
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %rax, %rax
    jmp     .Lz4_test
.Lz4:
    vmovupd %ymm0, (%r13,%rax,8)
    add     $4, %rax
.Lz4_test:
    cmp     %rbx, %rax
    jl      .Lz4
    jmp     .Lz1_test
.Lz1:
    vmovsd  %xmm0, (%r13,%rax,8)
    add     $1, %rax
.Lz1_test:
    cmp     %rsi, %rax
    jl      .Lz1

    /* ---- k loop ---- */
    test    %rdx, %rdx
    jle     .Lp1_i_next
    xor     %r15, %r15                  /* k = 0 */
    mov     %r10, %r11                  /* &B[0][0] */

.Lp1_k:
    vbroadcastsd (%r14,%r15,8), %ymm1   /* A[i][k] */
    vmulpd  %ymm14, %ymm1, %ymm1        /* s = alpha*A[i][k] */

    xor     %rax, %rax
    jmp     .Lp1_j4_test
.Lp1_j4:
    vmovupd (%r11,%rax,8), %ymm2        /* B[k][j..j+3] */
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%r13,%rax,8), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r13,%rax,8)
    add     $4, %rax
.Lp1_j4_test:
    cmp     %rbx, %rax
    jl      .Lp1_j4
    jmp     .Lp1_j1_test
.Lp1_j1:
    vmovsd  (%r11,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%r13,%rax,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r13,%rax,8)
    add     $1, %rax
.Lp1_j1_test:
    cmp     %rsi, %rax
    jl      .Lp1_j1

    lea     (%r11,%rsi,8), %r11         /* B row++ (stride nj) */
    add     $1, %r15
    cmp     %rdx, %r15
    jl      .Lp1_k

.Lp1_i_next:
    lea     (%r13,%rsi,8), %r13         /* tmp row++ (stride nj) */
    lea     (%r14,%rdx,8), %r14         /* A   row++ (stride nk) */
    add     $1, %r12
    cmp     %rdi, %r12
    jl      .Lp1_i

/* ==================== Phase 2: D = beta*D + tmp*C ==================== */
.Lphase2:
    test    %rcx, %rcx
    jle     .Ldone

    mov     24(%rbp), %r10              /* C */
    mov     32(%rbp), %r9               /* D */

    mov     %rcx, %rbx
    and     $-4, %rbx                   /* nl4 = nl & ~3 */

    xor     %r12, %r12                  /* i = 0 */
    mov     %r8,  %r13                  /* tmp row ptr */
    mov     %r9,  %r14                  /* D   row ptr */

.Lp2_i:
    /* ---- D row *= beta ---- */
    xor     %rax, %rax
    jmp     .Lp2b4_test
.Lp2b4:
    vmovupd (%r14,%rax,8), %ymm2
    vmulpd  %ymm13, %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%rax,8)
    add     $4, %rax
.Lp2b4_test:
    cmp     %rbx, %rax
    jl      .Lp2b4
    jmp     .Lp2b1_test
.Lp2b1:
    vmovsd  (%r14,%rax,8), %xmm2
    vmulsd  %xmm13, %xmm2, %xmm2
    vmovsd  %xmm2, (%r14,%rax,8)
    add     $1, %rax
.Lp2b1_test:
    cmp     %rcx, %rax
    jl      .Lp2b1

    /* ---- k loop over nj ---- */
    test    %rsi, %rsi
    jle     .Lp2_i_next
    xor     %r15, %r15                  /* k = 0 */
    mov     %r10, %r11                  /* &C[0][0] */

.Lp2_k:
    vbroadcastsd (%r13,%r15,8), %ymm1   /* tmp[i][k] */

    xor     %rax, %rax
    jmp     .Lp2_j4_test
.Lp2_j4:
    vmovupd (%r11,%rax,8), %ymm2        /* C[k][j..j+3] */
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%r14,%rax,8), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r14,%rax,8)
    add     $4, %rax
.Lp2_j4_test:
    cmp     %rbx, %rax
    jl      .Lp2_j4
    jmp     .Lp2_j1_test
.Lp2_j1:
    vmovsd  (%r11,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%r14,%rax,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r14,%rax,8)
    add     $1, %rax
.Lp2_j1_test:
    cmp     %rcx, %rax
    jl      .Lp2_j1

    lea     (%r11,%rcx,8), %r11         /* C row++ (stride nl) */
    add     $1, %r15
    cmp     %rsi, %r15
    jl      .Lp2_k

.Lp2_i_next:
    lea     (%r13,%rsi,8), %r13         /* tmp row++ (stride nj) */
    lea     (%r14,%rcx,8), %r14         /* D   row++ (stride nl) */
    add     $1, %r12
    cmp     %rdi, %r12
    jl      .Lp2_i

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
