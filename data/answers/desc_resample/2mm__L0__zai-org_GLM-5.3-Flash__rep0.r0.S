/* void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
 *          double *tmp, const double *A, const double *B, const double *C, double *D)
 *
 * tmp[i][j]   = sum_k alpha*A[i][k]*B[k][j]          (AVX over j, scalar tail)
 * D[i][j]     = D[i][j]*beta + sum_k tmp[i][k]*C[k][j]
 *
 * GNU assembler, AT&T syntax, System V AMD64 ABI.
 * Stack frame (64 bytes after 6 pushes):
 *   (%rsp)      alpha (double)
 *   8(%rsp)     beta  (double)
 *   16(%rsp)    nj*8
 *   24(%rsp)    nl*8
 *   32(%rsp)    nl
 *   40(%rsp)    nj
 *   120(%rsp)   tmp pointer (7th argument)
 *   128(%rsp)   A pointer
 *   136(%rsp)   B pointer
 *   144(%rsp)   C pointer
 *   152(%rsp)   D pointer
 * Dedicated vector registers:
 *   %ymm2 = alpha broadcast, %ymm3 = beta broadcast
 */
    .text
    .globl mm2
    .type  mm2, @function
mm2:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $64, %rsp

    /* save scalars, make broadcasts */
    vmovsd %xmm4, (%rsp)
    vmovsd %xmm5, 8(%rsp)
    vbroadcastsd (%rsp), %ymm2
    vbroadcastsd 8(%rsp), %ymm3

    mov  %rdi, %r15                 /* ni */
    mov  %rsi, 40(%rsp)             /* nj */
    mov  %rdx, %r14                 /* nk */
    mov  %rcx, %rax
    mov  %rax, 32(%rsp)             /* nl */
    shlq $3, %rax
    mov  %rax, 24(%rsp)             /* nl*8 */
    mov  %rsi, %rax
    shlq $3, %rax
    mov  %rax, 16(%rsp)             /* nj*8 */

    mov  120(%rsp), %r13            /* tmp base */
    mov  128(%rsp), %r12            /* A base */
    mov  136(%rsp), %rbx            /* B base */

/* ---------------- first loop: tmp = alpha * A * B ---------------- */
    xor  %ebp, %ebp                 /* i = 0 */
.Li1:
    mov  40(%rsp), %rsi             /* j remaining for this row */
    mov  %rbp, %rax
    imulq 16(%rsp), %rax            /* i*nj*8 */
    lea  (%r13,%rax), %r8           /* &tmp[i][0] (walking) */
    mov  %rbp, %rax
    imulq %r14, %rax                /* i*nk */
    shlq $3, %rax
    lea  (%r12,%rax), %r11          /* &A[i][0] */
    mov  %rbx, %r9                  /* walking B column-group pointer = B + 8*j */

.Lj1:
    cmp  $4, %rsi
    jb   .Lj1tail

    /* vector path: 4 j's at a time */
    vxorpd %ymm0, %ymm0, %ymm0      /* acc = 0.0 */
    mov  %r9, %rdx                  /* walks B rows: B[k][j..j+3] */
    xor  %ecx, %ecx                 /* k = 0 */
.Lk1:
    vmulsd (%r11,%rcx,8), %xmm2, %xmm1   /* s = alpha * A[i][k] */
    vbroadcastsd %xmm1, %ymm1
    vmulpd (%rdx), %ymm1, %ymm1          /* s * B[k][j..j+3] */
    vaddpd %ymm1, %ymm0, %ymm0           /* acc += ... (k order preserved) */
    add  16(%rsp), %rdx                  /* next B row */
    inc  %rcx
    cmp  %r14, %rcx
    jb   .Lk1
    vmovupd %ymm0, (%r8)
    add  $32, %r9                        /* B: 4 more columns */
    add  $32, %r8                        /* tmp: 4 more columns */
    sub  $4, %rsi
    jmp  .Lj1

.Lj1tail:
    test %rsi, %rsi
    jz   .Lj1done
.Lj1s:
    vxorpd %xmm0, %xmm0, %xmm0
    mov  %r9, %rdx
    xor  %ecx, %ecx
.Lk1s:
    vmulsd (%r11,%rcx,8), %xmm2, %xmm1   /* s = alpha * A[i][k] */
    vmulsd (%rdx), %xmm1, %xmm1          /* s * B[k][j] */
    vaddsd %xmm1, %xmm0, %xmm0
    add  16(%rsp), %rdx
    inc  %rcx
    cmp  %r14, %rcx
    jb   .Lk1s
    vmovsd %xmm0, (%r8)
    add  $8, %r9
    add  $8, %r8
    dec  %rsi
    jne  .Lj1s
.Lj1done:
    inc  %rbp
    cmp  %r15, %rbp
    jb   .Li1

/* ---------------- second loop: D = D*beta + tmp * C ---------------- */
    mov  152(%rsp), %r12            /* D base */
    mov  144(%rsp), %rbx            /* C base */
    xor  %ebp, %ebp                 /* i = 0 */
.Li2:
    mov  40(%rsp), %rsi             /* nj (k count, constant per row) */
    mov  %rsi, %rdi                 /* j remaining */
    mov  %rbp, %rax
    imulq 16(%rsp), %rax
    lea  (%r13,%rax), %r8           /* &tmp[i][0] */
    mov  %rbp, %rax
    imulq 24(%rsp), %rax            /* i*nl*8 */
    lea  (%r12,%rax), %r10          /* &D[i][0] (walking) */
    mov  %rbx, %r9                  /* walking C column-group pointer = C + 8*j */

.Lj2:
    cmp  $4, %rdi
    jb   .Lj2tail

    /* vector path */
    vmovupd (%r10), %ymm0
    vmulpd %ymm3, %ymm0, %ymm0           /* acc = D[i][j..j+3] * beta */
    mov  %r9, %rdx                       /* walks C rows: C[k][j..j+3] */
    xor  %ecx, %ecx                      /* k = 0 */
.Lk2:
    vbroadcastsd (%r8,%rcx,8), %ymm1     /* tmp[i][k] broadcast */
    vmulpd (%rdx), %ymm1, %ymm1          /* tmp[i][k] * C[k][j..j+3] */
    vaddpd %ymm1, %ymm0, %ymm0           /* acc += ... (k order preserved) */
    add  24(%rsp), %rdx                  /* next C row */
    inc  %rcx
    cmp  %rsi, %rcx
    jb   .Lk2
    vmovupd %ymm0, (%r10)
    add  $32, %r9                        /* C: 4 more columns */
    add  $32, %r10                       /* D: 4 more columns */
    sub  $4, %rdi
    jmp  .Lj2

.Lj2tail:
    test %rdi, %rdi
    jz   .Lj2done
.Lj2s:
    vmovsd (%r10), %xmm0                 /* D[i][j] */
    vmulsd %xmm3, %xmm0, %xmm0           /* * beta */
    mov  %r9, %rdx
    xor  %ecx, %ecx
.Lk2s:
    vmovsd (%r8,%rcx,8), %xmm1           /* tmp[i][k] */
    vmulsd (%rdx), %xmm1, %xmm1          /* * C[k][j] */
    vaddsd %xmm1, %xmm0, %xmm0
    add  24(%rsp), %rdx
    inc  %rcx
    cmp  %rsi, %rcx
    jb   .Lk2s
    vmovsd %xmm0, (%r10)
    add  $8, %r9
    add  $8, %r10
    dec  %rdi
    jne  .Lj2s
.Lj2done:
    inc  %rbp
    cmp  %r15, %rbp
    jb   .Li2

    vzeroupper
    add  $64, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
    .size mm2, .-mm2
