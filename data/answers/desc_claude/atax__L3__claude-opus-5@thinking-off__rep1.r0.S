    .text
    .globl atax
    .type atax, @function

// void atax(long m, long n, const double *A, const double *x,
//           double *y, double *tmp)
//   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

atax:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    // Guard: m >= 1 and n >= 1 guaranteed, but be safe.
    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone

    movq    %rdi, %r12          // m
    movq    %rsi, %r13          // n
    movq    %rdx, %r14          // A
    movq    %r8,  %r15          // y
    movq    %r9,  %rbx          // tmp
    movq    %rcx, %rbp          // x

    movq    %r13, %r10
    shlq    $3, %r10            // r10 = n*8 = row stride in bytes

    vzeroupper

// ---------------------------------------------------------------
// Pass 1: tmp[i] = dot(A[i,:], x)
// ---------------------------------------------------------------
    movq    %r14, %r11          // r11 = row pointer = A + i*n
    xorq    %rcx, %rcx          // i = 0

.Lrow_loop:
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3

    xorq    %rax, %rax          // j = 0
    movq    %r13, %rdx
    andq    $-16, %rdx          // n16 = n & ~15
    jz      .Ldot_tail4_pre

.Ldot_loop16:
    vmovupd 0(%r11,%rax,8), %ymm4
    vmovupd 32(%r11,%rax,8), %ymm5
    vmovupd 64(%r11,%rax,8), %ymm6
    vmovupd 96(%r11,%rax,8), %ymm7
    vmulpd  0(%rbp,%rax,8), %ymm4, %ymm4
    vmulpd  32(%rbp,%rax,8), %ymm5, %ymm5
    vmulpd  64(%rbp,%rax,8), %ymm6, %ymm6
    vmulpd  96(%rbp,%rax,8), %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    addq    $16, %rax
    cmpq    %rdx, %rax
    jb      .Ldot_loop16

.Ldot_tail4_pre:
    // combine the four accumulators
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    movq    %r13, %rdx
    andq    $-4, %rdx           // n4 = n & ~3
    cmpq    %rdx, %rax
    jae     .Ldot_reduce

.Ldot_loop4:
    vmovupd 0(%r11,%rax,8), %ymm4
    vmulpd  0(%rbp,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %rdx, %rax
    jb      .Ldot_loop4

.Ldot_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    // scalar tail j = n4 .. n-1
    cmpq    %r13, %rax
    jae     .Ldot_store

.Ldot_loop1:
    vmovsd  0(%r11,%rax,8), %xmm4
    vmulsd  0(%rbp,%rax,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $1, %rax
    cmpq    %r13, %rax
    jb      .Ldot_loop1

.Ldot_store:
    vmovsd  %xmm0, 0(%rbx,%rcx,8)   // tmp[i]
    addq    %r10, %r11              // advance row pointer
    addq    $1, %rcx
    cmpq    %r12, %rcx
    jb      .Lrow_loop

// ---------------------------------------------------------------
// Zero y[0..n-1]
// ---------------------------------------------------------------
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
    movq    %r13, %rdx
    andq    $-4, %rdx
    jz      .Lzero_tail

.Lzero_loop4:
    vmovupd %ymm0, 0(%r15,%rax,8)
    addq    $4, %rax
    cmpq    %rdx, %rax
    jb      .Lzero_loop4

.Lzero_tail:
    cmpq    %r13, %rax
    jae     .Lpass2

.Lzero_loop1:
    vmovsd  %xmm0, 0(%r15,%rax,8)
    addq    $1, %rax
    cmpq    %r13, %rax
    jb      .Lzero_loop1

// ---------------------------------------------------------------
// Pass 2: y[j] += tmp[i] * A[i,j]
// ---------------------------------------------------------------
.Lpass2:
    movq    %r14, %r11          // row pointer
    xorq    %rcx, %rcx          // i = 0

.Lrow2_loop:
    vbroadcastsd 0(%rbx,%rcx,8), %ymm15     // t = tmp[i] in all lanes

    xorq    %rax, %rax
    movq    %r13, %rdx
    andq    $-16, %rdx
    jz      .Lax_tail4_pre

.Lax_loop16:
    vmovupd 0(%r11,%rax,8), %ymm4
    vmovupd 32(%r11,%rax,8), %ymm5
    vmovupd 64(%r11,%rax,8), %ymm6
    vmovupd 96(%r11,%rax,8), %ymm7
    vmulpd  %ymm15, %ymm4, %ymm4
    vmulpd  %ymm15, %ymm5, %ymm5
    vmulpd  %ymm15, %ymm6, %ymm6
    vmulpd  %ymm15, %ymm7, %ymm7
    vaddpd  0(%r15,%rax,8), %ymm4, %ymm4
    vaddpd  32(%r15,%rax,8), %ymm5, %ymm5
    vaddpd  64(%r15,%rax,8), %ymm6, %ymm6
    vaddpd  96(%r15,%rax,8), %ymm7, %ymm7
    vmovupd %ymm4, 0(%r15,%rax,8)
    vmovupd %ymm5, 32(%r15,%rax,8)
    vmovupd %ymm6, 64(%r15,%rax,8)
    vmovupd %ymm7, 96(%r15,%rax,8)
    addq    $16, %rax
    cmpq    %rdx, %rax
    jb      .Lax_loop16

.Lax_tail4_pre:
    movq    %r13, %rdx
    andq    $-4, %rdx
    cmpq    %rdx, %rax
    jae     .Lax_tail1

.Lax_loop4:
    vmovupd 0(%r11,%rax,8), %ymm4
    vmulpd  %ymm15, %ymm4, %ymm4
    vaddpd  0(%r15,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, 0(%r15,%rax,8)
    addq    $4, %rax
    cmpq    %rdx, %rax
    jb      .Lax_loop4

.Lax_tail1:
    cmpq    %r13, %rax
    jae     .Lrow2_next

.Lax_loop1:
    vmovsd  0(%r11,%rax,8), %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  0(%r15,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, 0(%r15,%rax,8)
    addq    $1, %rax
    cmpq    %r13, %rax
    jb      .Lax_loop1

.Lrow2_next:
    addq    %r10, %r11
    addq    $1, %rcx
    cmpq    %r12, %rcx
    jb      .Lrow2_loop

    vzeroupper

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
