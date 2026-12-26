    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    /*
     * System V calling convention:
     *   rdi = tsteps
     *   rsi = n
     *   rdx = A
     *   rcx = B
     */
    cmp     $3, %rsi
    jl      .Ldone
    test    %rdi, %rdi
    jle     .Ldone

    push    %rbx
    push    %r8
    xor     %rbx, %rbx
    movq    %rbx, %xmm8                 /* xmm8 = 0.0 data  (broadcast) */
    shufpd  $0, %xmm8, %xmm8

    vmovddup %xmm8, %ymm0
    vinsertf128 $1, %xmm8, %ymm0, %ymm0 /* ymm0 = 0.0,0.0,0.0,0.0 */
    vmovsd  %xmm8, %xmm8, %xmm1         /* garbage; will set constant below */

    /* load constant 1/3 */
    movabs  $0x3FD5555555555555, %rax
    vmovq   %rax, %xmm7                  /* xmm7 = 1/3 scalar */
    vbroadcastsd %xmm7, %ymm7

    mov     %rsi, %r8
    sub     $2, %r8                      /* r8 = n-2 = # of interior points */

    /* pointers to element index 1 */
    lea     8(%rdx), %r9                 /* r9  = &A[1] */
    lea     8(%rcx), %r10                /* r10 = &B[1] */

    /* vector count: (n-2) & ~3  (multiples of 4) */
    mov     %r8, %r11
    and     $-4, %r11
    /* scalar count: (n-2) & 3 */
    mov     %r8, %r12
    and     $3, %r12

.Ltime:

    /* ---------------------------------------------------------- */
    /* Sweep 1: B[i] = (A[i-1] + A[i] + A[i+1]) * (1/3)           */
    /* ---------------------------------------------------------- */
    test    %r11, %r11
    je      .Ls1_tail
    mov     %r11, %eax
.Ls1_vec:
    sub     $4, %eax
    vmovupd -8(%r9,%rax,8), %ymm0   /* A[i-1..i+2] */
    vmovupd  0(%r9,%rax,8), %ymm1   /* A[i..i+3]   */
    vmovupd  8(%r9,%rax,8), %ymm2   /* A[i+1..i+4] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rax,8)
    ja      .Ls1_vec

.Ls1_tail:
    test    %r12, %r12
    jz      .Ls1_done
    mov     %r11, %eax
.Ls1_sca:
    movsd   -8(%r9,%rax,8), %xmm0
    addsd    0(%r9,%rax,8), %xmm0
    addsd    8(%r9,%rax,8), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, (%r10,%rax,8)
    inc     %rax
    dec     %r12
    jnz     .Ls1_sca
.Ls1_done:

    /* ---------------------------------------------------------- */
    /* Sweep 2: A[i] = (B[i-1] + B[i] + B[i+1]) * (1/3)           */
    /* ---------------------------------------------------------- */
    mov     %r8, %r12
    and     $3, %r12

    test    %r11, %r11
    je      .Ls2_tail
    mov     %r11, %eax
.Ls2_vec:
    sub     $4, %eax
    vmovupd -8(%r10,%rax,8), %ymm0
    vmovupd  0(%r10,%rax,8), %ymm1
    vmovupd  8(%r10,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rax,8)
    ja      .Ls2_vec

.Ls2_tail:
    test    %r12, %r12
    jz      .Ls2_done
    mov     %r11, %eax
.Ls2_sca:
    movsd   -8(%r10,%rax,8), %xmm0
    addsd    0(%r10,%rax,8), %xmm0
    addsd    8(%r10,%rax,8), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, (%r9,%rax,8)
    inc     %rax
    dec     %r12
    jnz     .Ls2_sca
.Ls2_done:

    dec     %rdi
    jnz     .Ltime

    pop     %r8
    pop     %rbx
.Ldone:
    ret
