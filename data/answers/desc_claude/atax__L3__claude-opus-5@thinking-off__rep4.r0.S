    .text
    .globl atax
    .type atax, @function

/*
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * Phase 1: tmp[i] = sum_j A[i*n+j] * x[j]        (i = 0..m-1)
 * Phase 2: y[j]   = sum_i A[i*n+j] * tmp[i]      (j = 0..n-1)
 */
atax:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* m and n are >= 1 per contract, but be defensive. */
    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    mov     %rdx, %r10          /* r10 = A base            */
    mov     %rsi, %r11
    shl     $3, %r11            /* r11 = n*8 = row stride in bytes */

/* ---------------------------------------------------------------- */
/* Phase 1: tmp = A * x                                             */
/* ---------------------------------------------------------------- */
    xor     %rbx, %rbx          /* rbx = i                 */
    mov     %r10, %r12          /* r12 = &A[i*n]           */

.Lp1_row:
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3

    xor     %rax, %rax          /* rax = j (element index) */

    /* --- 16 doubles per iteration --- */
    mov     %rsi, %r13
    and     $-16, %r13          /* r13 = n rounded down to 16 */
    test    %r13, %r13
    je      .Lp1_blk4_init

.Lp1_blk16:
    vmovupd (%r12,%rax,8), %ymm4
    vmovupd 32(%r12,%rax,8), %ymm5
    vmovupd 64(%r12,%rax,8), %ymm6
    vmovupd 96(%r12,%rax,8), %ymm7
    vmulpd  (%rcx,%rax,8), %ymm4, %ymm4
    vmulpd  32(%rcx,%rax,8), %ymm5, %ymm5
    vmulpd  64(%rcx,%rax,8), %ymm6, %ymm6
    vmulpd  96(%rcx,%rax,8), %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    add     $16, %rax
    cmp     %r13, %rax
    jb      .Lp1_blk16

.Lp1_blk4_init:
    /* --- 4 doubles per iteration --- */
    mov     %rsi, %r13
    and     $-4, %r13
    cmp     %r13, %rax
    jae     .Lp1_reduce

.Lp1_blk4:
    vmovupd (%r12,%rax,8), %ymm4
    vmulpd  (%rcx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    add     $4, %rax
    cmp     %r13, %rax
    jb      .Lp1_blk4

.Lp1_reduce:
    /* horizontal sum of ymm0..ymm3 */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    /* scalar tail */
    cmp     %rsi, %rax
    jae     .Lp1_store
.Lp1_tail:
    vmovsd  (%r12,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rax
    cmp     %rsi, %rax
    jb      .Lp1_tail

.Lp1_store:
    vmovsd  %xmm0, (%r9,%rbx,8)

    add     %r11, %r12          /* next row */
    inc     %rbx
    cmp     %rdi, %rbx
    jb      .Lp1_row

/* ---------------------------------------------------------------- */
/* Phase 2: y = A^T * tmp                                           */
/*   zero y, then for each row i: y += tmp[i] * A[i,:]              */
/* ---------------------------------------------------------------- */
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %rax, %rax
    mov     %rsi, %r13
    and     $-4, %r13
    test    %r13, %r13
    je      .Lp2_zero_tail

.Lp2_zero4:
    vmovupd %ymm0, (%r8,%rax,8)
    add     $4, %rax
    cmp     %r13, %rax
    jb      .Lp2_zero4

.Lp2_zero_tail:
    cmp     %rsi, %rax
    jae     .Lp2_rows
.Lp2_zero1:
    vmovsd  %xmm0, (%r8,%rax,8)
    inc     %rax
    cmp     %rsi, %rax
    jb      .Lp2_zero1

.Lp2_rows:
    xor     %rbx, %rbx          /* i = 0 */
    mov     %r10, %r12          /* &A[i*n] */

.Lp2_row:
    vbroadcastsd (%r9,%rbx,8), %ymm15   /* t = tmp[i] */

    xor     %rax, %rax

    mov     %rsi, %r13
    and     $-16, %r13
    test    %r13, %r13
    je      .Lp2_blk4_init

.Lp2_blk16:
    vmovupd (%r12,%rax,8), %ymm4
    vmovupd 32(%r12,%rax,8), %ymm5
    vmovupd 64(%r12,%rax,8), %ymm6
    vmovupd 96(%r12,%rax,8), %ymm7
    vmulpd  %ymm15, %ymm4, %ymm4
    vmulpd  %ymm15, %ymm5, %ymm5
    vmulpd  %ymm15, %ymm6, %ymm6
    vmulpd  %ymm15, %ymm7, %ymm7
    vaddpd  (%r8,%rax,8), %ymm4, %ymm4
    vaddpd  32(%r8,%rax,8), %ymm5, %ymm5
    vaddpd  64(%r8,%rax,8), %ymm6, %ymm6
    vaddpd  96(%r8,%rax,8), %ymm7, %ymm7
    vmovupd %ymm4, (%r8,%rax,8)
    vmovupd %ymm5, 32(%r8,%rax,8)
    vmovupd %ymm6, 64(%r8,%rax,8)
    vmovupd %ymm7, 96(%r8,%rax,8)
    add     $16, %rax
    cmp     %r13, %rax
    jb      .Lp2_blk16

.Lp2_blk4_init:
    mov     %rsi, %r13
    and     $-4, %r13
    cmp     %r13, %rax
    jae     .Lp2_tail_chk

.Lp2_blk4:
    vmovupd (%r12,%rax,8), %ymm4
    vmulpd  %ymm15, %ymm4, %ymm4
    vaddpd  (%r8,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r8,%rax,8)
    add     $4, %rax
    cmp     %r13, %rax
    jb      .Lp2_blk4

.Lp2_tail_chk:
    cmp     %rsi, %rax
    jae     .Lp2_next

.Lp2_tail:
    vmovsd  (%r12,%rax,8), %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  (%r8,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r8,%rax,8)
    inc     %rax
    cmp     %rsi, %rax
    jb      .Lp2_tail

.Lp2_next:
    add     %r11, %r12
    inc     %rbx
    cmp     %rdi, %rbx
    jb      .Lp2_row

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
