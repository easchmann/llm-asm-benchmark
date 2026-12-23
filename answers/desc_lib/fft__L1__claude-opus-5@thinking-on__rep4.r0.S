/* call-id: 459789 */
/* void fft(long n, const double *tw, const double *x, double *y)
 *
 * Iterative radix-2 decimation-in-time FFT.
 *   rdi = n, rsi = tw, rdx = x, rcx = y
 *
 * Twiddle table: tw[m] = w^m for 0 <= m < n/2, w primitive n-th root of unity
 * (w(m+n/2) = -w(m)).  For a stage of transform length "len" the required
 * root is w^(n/len), hence the table is walked with stride n/len.
 */

    .text
    .globl  fft
    .type   fft, @function
    .p2align 4
fft:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14              /* n                     */
    movq    %rsi, %r15              /* tw                    */
    movq    %rcx, %r13              /* y                     */
                                    /* rdx = x               */
    movq    %r14, %r12
    shlq    $4, %r12                /* r12 = 16*n (bytes)    */

    cmpq    $1, %r14
    ja      .Lbitrev

    /* n == 1 : y[0] = x[0] */
    vmovupd (%rdx), %xmm0
    vmovupd %xmm0, (%r13)
    jmp     .Ldone

/* ---------------- bit-reversal permutation copy x -> y ---------------- */
.Lbitrev:
    movq    %r14, %r8
    shlq    $3, %r8                 /* top bit = 16*(n/2) = 8n   */
    xorq    %rax, %rax              /* i  (byte offset into x)   */
    xorq    %r9, %r9                /* j  (byte offset into y)   */
    .p2align 4
.Lbrloop:
    vmovupd (%rdx,%rax), %xmm0
    vmovupd %xmm0, (%r13,%r9)
    addq    $16, %rax
    movq    %r8, %rbx               /* bit = 8n                  */
.Lbr2:
    testq   %rbx, %r9
    jz      .Lbr3
    xorq    %rbx, %r9
    shrq    $1, %rbx
    jmp     .Lbr2
.Lbr3:
    orq     %rbx, %r9
    cmpq    %r12, %rax
    jb      .Lbrloop

/* ------------------------------ stages -------------------------------- */
    movq    $2, %r8                 /* len                       */
    movq    %r14, %r10
    shlq    $3, %r10                /* tw byte stride = 16*(n/len) */

    .p2align 4
.Lstage:
    movq    %r8, %r9
    shrq    $1, %r9                 /* half = len/2              */
    movq    %r8, %rdi
    shlq    $4, %rdi                /* block size in bytes       */
    movq    %r9, %rsi
    shlq    $4, %rsi                /* half  size in bytes       */
    cmpq    $1, %r9
    je      .Lhalf1

/* ---- general stage : half >= 2, two butterflies at a time (AVX) ---- */
    xorq    %r11, %r11              /* block offset              */
    .p2align 4
.Lblk:
    leaq    (%r13,%r11), %rax       /* pa = &y[i]                */
    leaq    (%rax,%rsi), %rcx       /* pb = &y[i+half]           */
    movq    %r15, %rbp              /* twiddle pointer           */
    movq    %r9, %rdx               /* j counter                 */
    .p2align 4
.Linner:
    vmovupd (%rbp), %xmm2                   /* w_j                       */
    vmovupd (%rbp,%r10), %xmm3              /* w_{j+1}                   */
    vinsertf128 $1, %xmm3, %ymm2, %ymm2     /* [wr0,wi0,wr1,wi1]         */
    vmovddup %ymm2, %ymm4                   /* [wr0,wr0,wr1,wr1]         */
    vunpckhpd %ymm2, %ymm2, %ymm5           /* [wi0,wi0,wi1,wi1]         */
    vmovupd (%rcx), %ymm1                   /* b = [br0,bi0,br1,bi1]     */
    vshufpd $5, %ymm1, %ymm1, %ymm6         /* [bi0,br0,bi1,br1]         */
    vmulpd  %ymm1, %ymm4, %ymm4             /* wr*b                      */
    vmulpd  %ymm6, %ymm5, %ymm5             /* wi*swap(b)                */
    vaddsubpd %ymm5, %ymm4, %ymm4           /* t = w*b                   */
    vmovupd (%rax), %ymm0                   /* a                         */
    vaddpd  %ymm4, %ymm0, %ymm7
    vsubpd  %ymm4, %ymm0, %ymm3
    vmovupd %ymm7, (%rax)
    vmovupd %ymm3, (%rcx)
    addq    $32, %rax
    addq    $32, %rcx
    leaq    (%rbp,%r10,2), %rbp
    subq    $2, %rdx
    jnz     .Linner

    addq    %rdi, %r11
    cmpq    %r12, %r11
    jb      .Lblk
    jmp     .Lstage_next

/* ---- first stage : len == 2, twiddle is 1 ---- */
    .p2align 4
.Lhalf1:
    xorq    %r11, %r11
    .p2align 4
.Lh1:
    vmovupd (%r13,%r11), %xmm0
    vmovupd 16(%r13,%r11), %xmm1
    vaddpd  %xmm1, %xmm0, %xmm2
    vsubpd  %xmm1, %xmm0, %xmm3
    vmovupd %xmm2, (%r13,%r11)
    vmovupd %xmm3, 16(%r13,%r11)
    addq    $32, %r11
    cmpq    %r12, %r11
    jb      .Lh1

.Lstage_next:
    shlq    $1, %r8                 /* len *= 2                  */
    shrq    $1, %r10                /* stride /= 2               */
    cmpq    %r14, %r8
    jbe     .Lstage

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   fft, .-fft
    .section .note.GNU-stack,"",@progbits
