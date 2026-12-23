    .text
    .globl mvt
    .type mvt, @function

// void mvt(long n, double *x1, double *x2,
//          const double *y_1, const double *y_2, const double *A)

mvt:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp

    mov     %rdi, %r10        // n
    mov     %rsi, %r11        // x1
    mov     %rdx, %r12        // x2
    mov     %rcx, %r13        // y_1
    mov     %r8,  %r14        // y_2
    mov     %r9,  %r15        // A

    cmp     $4, %r10
    jl      .Lscalar_all

    // Blocked AVX2 path: process 4 rows/columns at a time
    mov     %r10, %rax
    xor     %edx, %edx
    mov     $4, %ecx
    div     %rcx               // rax = n/4, rdx = n%4
    mov     %rax, %r8          // number of 4-element blocks
    mov     %rdx, %r9          // remainder

    xor     %ebx, %ebx
.Lblock_loop:
    // ---- x1 = x1 + A * y_1 ----
    lea     (%r13,%rbx,8), %rax
    vmovupd (%rax), %ymm0      // y_1[4*block .. 4*block+3]

    lea     (%r11,%rbx,8), %rcx
    lea     (%r15,%rbx,8), %rax
    mov     $4, %rsi
.Lrow_loop:
    vmovupd (%rax), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm2
    vmovupd (%rcx), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm3
    vmovupd %ymm3, (%rcx)
    add     $32, %rax          // next row: 4 doubles
    add     $32, %rcx          // next x1 element
    dec     %rsi
    jnz     .Lrow_loop

    // ---- x2 = x2 + A^T * y_2 ----
    lea     (%r14,%rbx,8), %rax
    vmovupd (%rax), %ymm0      // y_2[4*block .. 4*block+3]

    lea     (%r12,%rbx,8), %rcx
    lea     (%r15,%rbx,8), %rax
    mov     $4, %rsi
.Lcol_loop:
    // Load A[0][col], A[1][col], A[2][col], A[3][col]
    vmovsd  (%rax), %xmm4
    vmovsd  (%rax,%r10,8), %xmm5
    mov     %r10, %rdx
    shl     $4, %rdx           // rdx = n*16
    vmovsd  (%rax,%rdx,1), %xmm6
    add     %r10, %rdx         // rdx = n*24
    vmovsd  (%rax,%rdx,1), %xmm7
    vinsertf128 $1, %xmm6, %ymm4, %ymm4
    vinsertf128 $1, %xmm7, %ymm5, %ymm5
    vshufpd  $0, %ymm5, %ymm4, %ymm1

    vmulpd  %ymm0, %ymm1, %ymm2
    vmovupd (%rcx), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm3
    vmovupd %ymm3, (%rcx)

    add     $8, %rax           // next column (one double)
    add     $32, %rcx          // next x2 element (4 doubles)
    dec     %rsi
    jnz     .Lcol_loop

    inc     %rbx
    cmp     %r8, %rbx
    jl      .Lblock_loop

    // Handle remainder
    test    %r9, %r9
    jz      .Ldone
    mov     %r9, %r10          // use remainder as new n for scalar tail

.Lscalar_all:
    // Scalar path for all n (when n<4) or for remainder
    xor     %ebx, %ebx         // i = 0
.Lscalar_i:
    // x1[i] = sum_j A[i*n+j] * y_1[j]
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %r9d, %r9d         // j = 0
.Lscalar_j1:
    mov     %r15, %rax
    mov     %rbx, %rcx
    imul    %r10, %rcx         // i*n
    lea     (%rax,%rcx,8), %rax
    lea     (%rax,%r9,8), %rax
    vmovsd  (%rax), %xmm1
    lea     (%r13,%r9,8), %rdx
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    inc     %r9
    cmp     %r10, %r9
    jl      .Lscalar_j1

    lea     (%r11,%rbx,8), %rax
    vmovsd  (%rax), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)

    // x2[i] = sum_j A[j*n+i] * y_2[j]
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %r9d, %r9d         // j = 0
.Lscalar_j2:
    mov     %r15, %rax
    mov     %r9, %rcx
    imul    %r10, %rcx         // j*n
    add     %rbx, %rcx         // j*n + i
    lea     (%rax,%rcx,8), %rax
    vmovsd  (%rax), %xmm1
    lea     (%r14,%r9,8), %rdx
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    inc     %r9
    cmp     %r10, %r9
    jl      .Lscalar_j2

    lea     (%r12,%rbx,8), %rax
    vmovsd  (%rax), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)

    inc     %rbx
    cmp     %r10, %rbx
    jl      .Lscalar_i

.Ldone:
    vzeroupper
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size mvt, .-mvt
