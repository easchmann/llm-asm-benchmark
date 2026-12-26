    .text
    .globl atax
    .type   atax, @function

/* void atax(long m, long n, const double *A, const double *x,
             double *y, double *tmp)
   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp         */

atax:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* m and n are >= 1 per contract, but be safe anyway. */
    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    /* ---------------- y[0..n-1] = 0.0 ---------------- */
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %ymm1, %ymm1, %ymm1
    xor     %rax, %rax
    mov     %rsi, %r10
    and     $-4, %r10               /* r10 = n & ~3 */
    jmp     .Lzchk
.Lzloop4:
    vmovupd %ymm1, (%r8,%rax,8)
    add     $4, %rax
.Lzchk:
    cmp     %r10, %rax
    jl      .Lzloop4
    jmp     .Lzchk1
.Lzloop1:
    vmovsd  %xmm0, (%r8,%rax,8)
    add     $1, %rax
.Lzchk1:
    cmp     %rsi, %rax
    jl      .Lzloop1

    /* ---------------- row loop ---------------- */
    mov     %rdx, %r11              /* r11 = row pointer = &A[i*n] */
    mov     %rsi, %r12
    shl     $3, %r12                /* r12 = n*8 = row stride in bytes */
    mov     %rsi, %r13
    and     $-16, %r13              /* r13 = n & ~15  (16-wide main body) */
    mov     %rsi, %r14
    and     $-4, %r14               /* r14 = n & ~3   (4-wide cleanup) */
    xor     %rbx, %rbx              /* rbx = i */

.Lrow:
    /* ===== phase 1: s = sum_j A[i][j] * x[j] ===== */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    xor     %rax, %rax
    cmp     %r13, %rax
    jge     .Ldot4chk

.Ldot16:
    vmovupd   (%r11,%rax,8), %ymm4
    vmovupd 32(%r11,%rax,8), %ymm5
    vmovupd 64(%r11,%rax,8), %ymm6
    vmovupd 96(%r11,%rax,8), %ymm7
    vmulpd    (%rcx,%rax,8), %ymm4, %ymm4
    vmulpd  32(%rcx,%rax,8), %ymm5, %ymm5
    vmulpd  64(%rcx,%rax,8), %ymm6, %ymm6
    vmulpd  96(%rcx,%rax,8), %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    add     $16, %rax
    cmp     %r13, %rax
    jl      .Ldot16

.Ldot4chk:
    /* fold the four accumulators down to ymm0 */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    cmp     %r14, %rax
    jge     .Ldotred
.Ldot4:
    vmovupd (%r11,%rax,8), %ymm4
    vmulpd  (%rcx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    add     $4, %rax
    cmp     %r14, %rax
    jl      .Ldot4

.Ldotred:
    /* horizontal sum of ymm0 -> xmm8 (scalar) */
    vextractf128 $1, %ymm0, %xmm5
    vaddpd  %xmm5, %xmm0, %xmm5         /* [a0+a2, a1+a3] */
    vunpckhpd %xmm5, %xmm5, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm8         /* scalar sum */

    cmp     %rsi, %rax
    jge     .Ldotstore
.Ldot1:
    vmovsd  (%r11,%rax,8), %xmm4
    vmulsd  (%rcx,%rax,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm8, %xmm8
    add     $1, %rax
    cmp     %rsi, %rax
    jl      .Ldot1

.Ldotstore:
    vmovsd  %xmm8, (%r9,%rbx,8)         /* tmp[i] = s */

    /* ===== phase 2: y[j] += A[i][j] * s ===== */
    vbroadcastsd %xmm8, %ymm9
    xor     %rax, %rax
    cmp     %r13, %rax
    jge     .Lax4chk

.Lax16:
    vmovupd   (%r11,%rax,8), %ymm4
    vmovupd 32(%r11,%rax,8), %ymm5
    vmovupd 64(%r11,%rax,8), %ymm6
    vmovupd 96(%r11,%rax,8), %ymm7
    vmulpd  %ymm9, %ymm4, %ymm4
    vmulpd  %ymm9, %ymm5, %ymm5
    vmulpd  %ymm9, %ymm6, %ymm6
    vmulpd  %ymm9, %ymm7, %ymm7
    vaddpd    (%r8,%rax,8), %ymm4, %ymm4
    vaddpd  32(%r8,%rax,8), %ymm5, %ymm5
    vaddpd  64(%r8,%rax,8), %ymm6, %ymm6
    vaddpd  96(%r8,%rax,8), %ymm7, %ymm7
    vmovupd %ymm4,   (%r8,%rax,8)
    vmovupd %ymm5, 32(%r8,%rax,8)
    vmovupd %ymm6, 64(%r8,%rax,8)
    vmovupd %ymm7, 96(%r8,%rax,8)
    add     $16, %rax
    cmp     %r13, %rax
    jl      .Lax16

.Lax4chk:
    cmp     %r14, %rax
    jge     .Lax1chk
.Lax4:
    vmovupd (%r11,%rax,8), %ymm4
    vmulpd  %ymm9, %ymm4, %ymm4
    vaddpd  (%r8,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r8,%rax,8)
    add     $4, %rax
    cmp     %r14, %rax
    jl      .Lax4

.Lax1chk:
    cmp     %rsi, %rax
    jge     .Lrownext
.Lax1:
    vmovsd  (%r11,%rax,8), %xmm4
    vmulsd  %xmm8, %xmm4, %xmm4
    vaddsd  (%r8,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r8,%rax,8)
    add     $1, %rax
    cmp     %rsi, %rax
    jl      .Lax1

.Lrownext:
    add     %r12, %r11                  /* advance row pointer */
    add     $1, %rbx
    cmp     %rdi, %rbx
    jl      .Lrow

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   atax, .-atax
    .section .note.GNU-stack,"",@progbits
