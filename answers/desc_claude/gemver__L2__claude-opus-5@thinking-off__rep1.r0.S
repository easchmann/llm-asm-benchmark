    .text
    .globl gemver
    .type   gemver, @function

// void gemver(long n, double alpha, double beta, double *A,
//             const double *u1, const double *v1,
//             const double *u2, const double *v2,
//             double *w, double *x, const double *y, const double *z)
//
//  rdi  = n
//  xmm0 = alpha      xmm1 = beta
//  rsi  = A
//  rdx  = u1    rcx = v1    r8 = u2    r9 = v2
//  stack (at entry): 8(%rsp)=w  16(%rsp)=x  24(%rsp)=y  32(%rsp)=z

// frame layout (after prologue, relative to %rbp):
//   -8   w
//  -16   x
//  -24   y
//  -32   z
//  -40   u1
//  -48   v1
//  -56   u2
//  -64   v2
//  -72   alpha
//  -80   beta

gemver:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $112, %rsp                  // locals (keeps 16B alignment)

    test    %rdi, %rdi
    jle     .Lepilogue

    mov     %rdi, %r14                  // n
    mov     %rsi, %r15                  // A

    mov     %rdx, -40(%rbp)             // u1
    mov     %rcx, -48(%rbp)             // v1
    mov     %r8,  -56(%rbp)             // u2
    mov     %r9,  -64(%rbp)             // v2
    vmovsd  %xmm0, -72(%rbp)            // alpha
    vmovsd  %xmm1, -80(%rbp)            // beta

    mov     16(%rbp), %rax              // w
    mov     %rax, -8(%rbp)
    mov     24(%rbp), %rax              // x
    mov     %rax, -16(%rbp)
    mov     32(%rbp), %rax              // y
    mov     %rax, -24(%rbp)
    mov     40(%rbp), %rax              // z
    mov     %rax, -32(%rbp)

    lea     0(,%r14,8), %rbx            // row stride in bytes = 8*n

    mov     %r14, %r13
    and     $-4, %r13                   // n4 = n & ~3  (vector trip count)

// =====================================================================
// Step 1:  A = A + u1*v1^T + u2*v2^T
//          A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
// =====================================================================
    mov     -40(%rbp), %r10             // u1
    mov     -56(%rbp), %r11             // u2
    mov     -48(%rbp), %rsi             // v1
    mov     -64(%rbp), %rdi             // v2

    xor     %r8, %r8                    // i = 0
    mov     %r15, %r9                   // &A[i][0]

.L1_row:
    vbroadcastsd (%r10,%r8,8), %ymm0    // u1[i]
    vbroadcastsd (%r11,%r8,8), %ymm1    // u2[i]

    xor     %rcx, %rcx                  // j = 0
    test    %r13, %r13
    jz      .L1_tail

.L1_vec:
    vmovupd (%rsi,%rcx,8), %ymm2        // v1[j..j+3]
    vmovupd (%rdi,%rcx,8), %ymm3        // v2[j..j+3]
    vmulpd  %ymm0, %ymm2, %ymm2         // u1[i]*v1[j..]
    vmulpd  %ymm1, %ymm3, %ymm3         // u2[i]*v2[j..]
    vmovupd (%r9,%rcx,8), %ymm4         // A[i][j..]
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%r9,%rcx,8)
    add     $4, %rcx
    cmp     %r13, %rcx
    jb      .L1_vec

.L1_tail:
    cmp     %r14, %rcx
    jae     .L1_next
.L1_tail_loop:
    vmovsd  (%rsi,%rcx,8), %xmm2
    vmovsd  (%rdi,%rcx,8), %xmm3
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  (%r9,%rcx,8), %xmm4
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9,%rcx,8)
    inc     %rcx
    cmp     %r14, %rcx
    jb      .L1_tail_loop

.L1_next:
    add     %rbx, %r9
    inc     %r8
    cmp     %r14, %r8
    jb      .L1_row

// =====================================================================
// Step 2a:  x = x + z
// =====================================================================
    mov     -16(%rbp), %rsi             // x
    mov     -32(%rbp), %rdi             // z
    xor     %rcx, %rcx
    test    %r13, %r13
    jz      .L2a_tail
.L2a_vec:
    vmovupd (%rsi,%rcx,8), %ymm0
    vaddpd  (%rdi,%rcx,8), %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rcx,8)
    add     $4, %rcx
    cmp     %r13, %rcx
    jb      .L2a_vec
.L2a_tail:
    cmp     %r14, %rcx
    jae     .L2b_init
.L2a_tail_loop:
    vmovsd  (%rsi,%rcx,8), %xmm0
    vaddsd  (%rdi,%rcx,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rcx,8)
    inc     %rcx
    cmp     %r14, %rcx
    jb      .L2a_tail_loop

// =====================================================================
// Step 2b:  x += beta * A^T * y
//           traversed by rows:  x[j] += (beta*y[i]) * A[i][j]
// =====================================================================
.L2b_init:
    mov     -16(%rbp), %rsi             // x
    mov     -24(%rbp), %rdi             // y
    xor     %r8, %r8                    // i = 0
    mov     %r15, %r9                   // &A[i][0]

.L2b_row:
    vmovsd  -80(%rbp), %xmm7            // beta
    vmulsd  (%rdi,%r8,8), %xmm7, %xmm7  // beta*y[i]
    vbroadcastsd %xmm7, %ymm7

    xor     %rcx, %rcx
    test    %r13, %r13
    jz      .L2b_tail
.L2b_vec:
    vmovupd (%r9,%rcx,8), %ymm0         // A[i][j..]
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd (%rsi,%rcx,8), %ymm1        // x[j..]
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rcx,8)
    add     $4, %rcx
    cmp     %r13, %rcx
    jb      .L2b_vec
.L2b_tail:
    cmp     %r14, %rcx
    jae     .L2b_next
.L2b_tail_loop:
    vmovsd  (%r9,%rcx,8), %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vmovsd  (%rsi,%rcx,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%rcx,8)
    inc     %rcx
    cmp     %r14, %rcx
    jb      .L2b_tail_loop
.L2b_next:
    add     %rbx, %r9
    inc     %r8
    cmp     %r14, %r8
    jb      .L2b_row

// =====================================================================
// Step 3:  w = w + alpha * A * x
//          w[i] += alpha * dot(A[i][*], x)
// =====================================================================
    mov     -8(%rbp), %r10              // w
    mov     -16(%rbp), %rsi             // x

    mov     %r14, %r12
    and     $-8, %r12                   // n8 = n & ~7

    xor     %r8, %r8                    // i = 0
    mov     %r15, %r9                   // &A[i][0]

.L3_row:
    vxorpd  %ymm0, %ymm0, %ymm0         // acc0
    vxorpd  %ymm1, %ymm1, %ymm1         // acc1
    xor     %rcx, %rcx                  // j = 0

    test    %r12, %r12
    jz      .L3_v4
.L3_vec8:
    vmovupd (%r9,%rcx,8), %ymm2
    vmovupd 32(%r9,%rcx,8), %ymm3
    vmulpd  (%rsi,%rcx,8), %ymm2, %ymm2
    vmulpd  32(%rsi,%rcx,8), %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    add     $8, %rcx
    cmp     %r12, %rcx
    jb      .L3_vec8

.L3_v4:
    vaddpd  %ymm1, %ymm0, %ymm0
    cmp     %r13, %rcx
    jae     .L3_reduce
.L3_vec4:
    vmovupd (%r9,%rcx,8), %ymm2
    vmulpd  (%rsi,%rcx,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     $4, %rcx
    cmp     %r13, %rcx
    jb      .L3_vec4

.L3_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0         // scalar dot so far

    cmp     %r14, %rcx
    jae     .L3_store
.L3_tail_loop:
    vmovsd  (%r9,%rcx,8), %xmm2
    vmulsd  (%rsi,%rcx,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    inc     %rcx
    cmp     %r14, %rcx
    jb      .L3_tail_loop

.L3_store:
    vmulsd  -72(%rbp), %xmm0, %xmm0     // * alpha
    vaddsd  (%r10,%r8,8), %xmm0, %xmm0  // + w[i]
    vmovsd  %xmm0, (%r10,%r8,8)

    add     %rbx, %r9
    inc     %r8
    cmp     %r14, %r8
    jb      .L3_row

.Lepilogue:
    vzeroupper
    lea     -40(%rbp), %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
