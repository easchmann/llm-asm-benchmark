    .text
    .globl atax
    .type atax, @function

/* void atax(long m, long n, const double *A, const double *x,
             double *y, double *tmp)
   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp            */

atax:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12          /* m */
    mov     %rsi, %r13          /* n */
    mov     %rdx, %r14          /* A */
    mov     %rcx, %r15          /* x */
    /* r8 = y, r9 = tmp */

    test    %r12, %r12
    jle     .Ldone
    test    %r13, %r13
    jle     .Ldone

    /* ---- zero y[0..n-1] ---- */
    vpxor   %xmm0, %xmm0, %xmm0
    xor     %rax, %rax
    mov     %r13, %rbx
    and     $-4, %rbx           /* n & ~3 */
.Lzero4:
    cmp     %rbx, %rax
    jge     .Lzero1_start
    vmovupd %ymm0, (%r8,%rax,8)
    add     $4, %rax
    jmp     .Lzero4
.Lzero1_start:
.Lzero1:
    cmp     %r13, %rax
    jge     .Lpass1
    vmovsd  %xmm0, (%r8,%rax,8)
    inc     %rax
    jmp     .Lzero1
    /* ------------------------------------------------------------
       Pass 1: tmp[i] = sum_j A[i*n+j] * x[j]
       ------------------------------------------------------------ */
.Lpass1:
    xor     %rbp, %rbp          /* i = 0 */
    mov     %r14, %r11          /* row pointer = A */
    mov     %r13, %rbx
    and     $-4, %rbx           /* n4 = n & ~3 */

.Lrow1:
    cmp     %r12, %rbp
    jge     .Lpass2

    vxorpd  %ymm1, %ymm1, %ymm1     /* acc vector */
    vxorpd  %xmm2, %xmm2, %xmm2     /* acc scalar */
    xor     %rax, %rax              /* j */

.Lp1_v:
    cmp     %rbx, %rax
    jge     .Lp1_s_start
    vmovupd (%r11,%rax,8), %ymm3
    vmovupd (%r15,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    add     $4, %rax
    jmp     .Lp1_v

.Lp1_s_start:
.Lp1_s:
    cmp     %r13, %rax
    jge     .Lp1_red
    vmovsd  (%r11,%rax,8), %xmm3
    vmovsd  (%r15,%rax,8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    inc     %rax
    jmp     .Lp1_s

.Lp1_red:
    vextractf128 $1, %ymm1, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r9,%rbp,8)

    lea     (%r11,%r13,8), %r11     /* next row */
    inc     %rbp
    jmp     .Lrow1

    /* ------------------------------------------------------------
       Pass 2: y[j] += A[i*n+j] * tmp[i]
       ------------------------------------------------------------ */
.Lpass2:
    xor     %rbp, %rbp
    mov     %r14, %r11

.Lrow2:
    cmp     %r12, %rbp
    jge     .Ldone

    vbroadcastsd (%r9,%rbp,8), %ymm0    /* tmp[i] */
    xor     %rax, %rax

.Lp2_v:
    cmp     %rbx, %rax
    jge     .Lp2_s_start
    vmovupd (%r11,%rax,8), %ymm3
    vmovupd (%r8,%rax,8), %ymm4
    vmulpd  %ymm0, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r8,%rax,8)
    add     $4, %rax
    jmp     .Lp2_v

.Lp2_s_start:
.Lp2_s:
    cmp     %r13, %rax
    jge     .Lp2_next
    vmovsd  (%r11,%rax,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  (%r8,%rax,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r8,%rax,8)
    inc     %rax
    jmp     .Lp2_s

.Lp2_next:
    lea     (%r11,%r13,8), %r11
    inc     %rbp
    jmp     .Lrow2

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
