/* void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
 *          double *tmp, const double *A, const double *B, const double *C,
 *          double *D)
 *
 * tmp = alpha * A * B ;  D = beta * D + tmp * C
 * All matrices row-major. AVX (256-bit), System V ABI, GNU/AT&T syntax.
 */
    .text
    .globl mm2
    .type mm2, @function
    .p2align 4
mm2:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    /* rsp now = entry_rsp - 48; return addr at 48(%rsp),
       B at 56(%rsp), C at 64(%rsp), D at 72(%rsp). */
    mov  56(%rsp), %r10            /* B                                    */
    mov  64(%rsp), %r11            /* C                                    */
    mov  72(%rsp), %r12            /* D                                    */
    sub  $16, %rsp                 /* local slots: 0(%rsp)=nl, 8(%rsp)=ni  */
    mov  %rdi, 8(%rsp)             /* save ni for phase 2                  */
    mov  %rcx, 0(%rsp)             /* save nl for phase 2                  */

    /* Args: ni=rdi nj=rsi nk=rdx nl=rcx alpha=xmm0 beta=xmm1
       tmp=r8 A=r9, B=r10 C=r11 D=r12. */

    vbroadcastsd %xmm1, %ymm3      /* ymm3 = beta                          */

    mov  %r8,  %r13                /* row pointer into tmp                 */
    mov  %r9,  %r14                /* row pointer into A                   */
    mov  %rdi, %rbx                /* i counter = ni                       */
    mov  %rsi, %rax
    and  $-4,  %rax
    shl  $3,   %rax
    mov  %rax, %r9                 /* r9 = 8 * (nj & ~3) : vector bytes    */

/* ------------------------------------------------------------------ */
/* Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]                */
/*   rbx=i  r13=tmp row  r14=A row  rbp=k  r15=B row  rsi=nj  rdx=nk   */
/* ------------------------------------------------------------------ */
.Lp1row:
    /* zero the tmp row (vector part) */
    lea  (%r13,%r9), %rax
    mov  %r13, %rdi
    test %r9, %r9
    jz   .L1zt
    vxorps %ymm4, %ymm4, %ymm4
.L1zv:
    vmovupd %ymm4, (%rdi)
    add  $32, %rdi
    cmp  %rax, %rdi
    jb   .L1zv
.L1zt:
    /* zero the tmp row (scalar tail) */
    mov  %r9,  %rax
    shr  $3,   %rax
    mov  %rsi, %rcx
    sub  %rax, %rcx
    lea  (%r13,%r9), %rdi
    jrcxz .L1zd
.L1zs:
    movq $0, (%rdi)
    add  $8,  %rdi
    dec  %rcx
    jnz  .L1zs
.L1zd:
    xor  %ebp, %ebp                /* k = 0          */
    mov  %r10, %r15                /* B row pointer  */
.L1k:
    vmulsd (%r14,%rbp,8), %xmm0, %xmm4     /* s = alpha * A[i][k] */
    vbroadcastsd %xmm4, %ymm2
    xor  %eax, %eax
    test %r9, %r9
    jz   .L1kt
.L1kv:
    vmovupd (%r15,%rax), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  (%r13,%rax), %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax)
    add  $32, %rax
    cmp  %r9, %rax
    jb   .L1kv
.L1kt:
    mov  %r9,  %rax                /* j = nj & ~3 */
    shr  $3,   %rax
    mov  %rsi, %rcx
    sub  %rax, %rcx
    lea  (%r15,%rax,8), %rdi
    jrcxz .L1kd
.L1ks:
    vmulsd (%rdi), %xmm2, %xmm4
    vaddsd (%r13,%rax,8), %xmm4, %xmm4
    vmovsd %xmm4, (%r13,%rax,8)
    add  $8,  %rdi
    inc  %rax
    dec  %rcx
    jnz  .L1ks
.L1kd:
    lea  (%r15,%rsi,8), %r15       /* next B row */
    inc  %rbp
    cmp  %rdx, %rbp
    jb   .L1k
    lea  (%r13,%rsi,8), %r13       /* next tmp row (8*nj) */
    lea  (%r14,%rdx,8), %r14       /* next A row   (8*nk) */
    dec  %rbx
    jnz  .Lp1row

/* ------------------------------------------------------------------ */
/* Phase 2: D[i][l] = beta * D[i][l] + sum_j tmp[i][j] * C[j][l]       */
/*   rbx=i  r13=tmp row  r14=D row  rbp=j  r15=C row  rsi=nj  rcx=nl   */
/* ------------------------------------------------------------------ */
    mov  0(%rsp), %rcx             /* nl     */
    mov  8(%rsp), %rbx             /* i = ni */
    mov  %r8,  %r13                /* row pointer into tmp */
    mov  %r12, %r14                /* row pointer into D   */
    mov  %rcx, %r9
    and  $-4,  %r9
    shl  $3,   %r9                 /* r9 = 8 * (nl & ~3) : vector bytes */

.Lp2row:
    /* scale D row by beta (vector part) */
    test %r9, %r9
    jz   .L2st
    xor  %eax, %eax
    mov  %r14, %rdi
.L2sv:
    vmovupd (%rdi), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rdi)
    add  $32, %rdi
    add  $32, %rax
    cmp  %r9, %rax
    jb   .L2sv
.L2st:
    /* scale D row by beta (scalar tail) */
    mov  %r9,  %rax
    shr  $3,   %rax
    mov  %rcx, %rdx
    sub  %rax, %rdx
    lea  (%r14,%r9), %rdi
    test %rdx, %rdx
    jz   .L2sd
.L2ss:
    vmulsd (%rdi), %xmm3, %xmm4
    vmovsd %xmm4, (%rdi)
    add  $8,  %rdi
    dec  %rdx
    jnz  .L2ss
.L2sd:
    mov  %r11, %r15                /* C row pointer */
    xor  %ebp, %ebp                /* j = 0 */
.L2j:
    vmovsd (%r13,%rbp,8), %xmm2    /* s = tmp[i][j] */
    vbroadcastsd %xmm2, %ymm2
    xor  %eax, %eax
    test %r9, %r9
    jz   .L2lt
.L2lv:
    vmovupd (%r15,%rax), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  (%r14,%rax), %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax)
    add  $32, %rax
    cmp  %r9, %rax
    jb   .L2lv
.L2lt:
    mov  %r9,  %rax                /* l = nl & ~3 */
    shr  $3,   %rax
    mov  %rcx, %rdx
    sub  %rax, %rdx
    lea  (%r15,%r9), %rdi
    test %rdx, %rdx
    jz   .L2ld
.L2ls:
    vmulsd (%rdi), %xmm2, %xmm4
    vaddsd (%r14,%rax,8), %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rax,8)
    add  $8,  %rdi
    inc  %rax
    dec  %rdx
    jnz  .L2ls
.L2ld:
    lea  (%r15,%rcx,8), %r15       /* next C row (8*nl) */
    inc  %rbp
    cmp  %rsi, %rbp
    jb   .L2j
    lea  (%r13,%rsi,8), %r13       /* next tmp row (8*nj) */
    lea  (%r14,%rcx,8), %r14       /* next D row   (8*nl) */
    dec  %rbx
    jnz  .Lp2row

    add  $16, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    vzeroupper
    ret
    .size mm2, .-mm2
