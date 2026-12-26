    .text
    .globl atax
    .type atax, @function

/* void atax(long m, long n, const double *A, const double *x,
             double *y, double *tmp)
   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp  */

atax:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

/* ---- zero y[0..n-1] ---- */
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %rax, %rax
    mov     %rsi, %r10
    and     $-4, %r10              /* n & ~3 */
    jz      .Lzt
.Lz4:
    vmovupd %ymm0, (%r8,%rax,8)
    add     $4, %rax
    cmp     %r10, %rax
    jb      .Lz4
.Lzt:
    cmp     %rsi, %rax
    jae     .Lzdone
.Lz1:
    vmovsd  %xmm0, (%r8,%rax,8)
    inc     %rax
    cmp     %rsi, %rax
    jb      .Lz1
.Lzdone:

/* ---- precompute loop bounds ----
   r11 = n & ~15  (16-wide main body count)
   r12 = n & ~3   (4-wide body count)
   r13 = n*8      (row stride in bytes)
   r14 = A row pointer
   rbx = i counter                                 */
    mov     %rsi, %r11
    and     $-16, %r11
    mov     %rsi, %r12
    and     $-4, %r12
    mov     %rsi, %r13
    shl     $3, %r13
    mov     %rdx, %r14
    xor     %rbx, %rbx

.Lrow:
/* ===== Pass 1: tmp_i = sum_j A[i][j] * x[j] ===== */
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7
    xor     %rax, %rax

    test    %r11, %r11
    jz      .Ld4chk
.Ld16:
    vmovupd (%r14,%rax,8), %ymm0
    vmovupd 32(%r14,%rax,8), %ymm1
    vmovupd 64(%r14,%rax,8), %ymm2
    vmovupd 96(%r14,%rax,8), %ymm3
    vmulpd  (%rcx,%rax,8), %ymm0, %ymm0
    vmulpd  32(%rcx,%rax,8), %ymm1, %ymm1
    vmulpd  64(%rcx,%rax,8), %ymm2, %ymm2
    vmulpd  96(%rcx,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm0, %ymm4, %ymm4
    vaddpd  %ymm1, %ymm5, %ymm5
    vaddpd  %ymm2, %ymm6, %ymm6
    vaddpd  %ymm3, %ymm7, %ymm7
    add     $16, %rax
    cmp     %r11, %rax
    jb      .Ld16

.Ld4chk:
    cmp     %r12, %rax
    jae     .Ldred
.Ld4:
    vmovupd (%r14,%rax,8), %ymm0
    vmulpd  (%rcx,%rax,8), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    add     $4, %rax
    cmp     %r12, %rax
    jb      .Ld4

.Ldred:
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm7, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    vextractf128 $1, %ymm4, %xmm1
    vaddpd  %xmm1, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm4      /* xmm4 = partial sum */

/* scalar tail of dot product */
    cmp     %rsi, %rax
    jae     .Ldfin
.Ld1:
    vmovsd  (%r14,%rax,8), %xmm0
    vmulsd  (%rcx,%rax,8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4
    inc     %rax
    cmp     %rsi, %rax
    jb      .Ld1
.Ldfin:
    vmovsd  %xmm4, (%r9,%rbx,8)      /* tmp[i] */
    vbroadcastsd %xmm4, %ymm15       /* t = tmp[i] splatted */

/* ===== Pass 2: y[j] += A[i][j] * t ===== */
    xor     %rax, %rax
    test    %r11, %r11
    jz      .La4chk
.La16:
    vmovupd (%r14,%rax,8), %ymm0
    vmovupd 32(%r14,%rax,8), %ymm1
    vmovupd 64(%r14,%rax,8), %ymm2
    vmovupd 96(%r14,%rax,8), %ymm3
    vmovupd (%r8,%rax,8), %ymm4
    vmovupd 32(%r8,%rax,8), %ymm5
    vmovupd 64(%r8,%rax,8), %ymm6
    vmovupd 96(%r8,%rax,8), %ymm7
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3
    vaddpd  %ymm0, %ymm4, %ymm4
    vaddpd  %ymm1, %ymm5, %ymm5
    vaddpd  %ymm2, %ymm6, %ymm6
    vaddpd  %ymm3, %ymm7, %ymm7
    vmovupd %ymm4, (%r8,%rax,8)
    vmovupd %ymm5, 32(%r8,%rax,8)
    vmovupd %ymm6, 64(%r8,%rax,8)
    vmovupd %ymm7, 96(%r8,%rax,8)
    add     $16, %rax
    cmp     %r11, %rax
    jb      .La16

.La4chk:
    cmp     %r12, %rax
    jae     .Latail
.La4:
    vmovupd (%r14,%rax,8), %ymm0
    vmovupd (%r8,%rax,8), %ymm4
    vmulpd  %ymm15, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    vmovupd %ymm4, (%r8,%rax,8)
    add     $4, %rax
    cmp     %r12, %rax
    jb      .La4

.Latail:
    cmp     %rsi, %rax
    jae     .Lanext
.La1:
    vmovsd  (%r14,%rax,8), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd  (%r8,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rax,8)
    inc     %rax
    cmp     %rsi, %rax
    jb      .La1

.Lanext:
    add     %r13, %r14               /* next row of A */
    inc     %rbx
    cmp     %rdi, %rbx
    jb      .Lrow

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
