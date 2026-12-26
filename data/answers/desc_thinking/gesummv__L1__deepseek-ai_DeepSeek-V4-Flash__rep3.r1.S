    .text
    .globl  gesummv
    .type   gesummv, @function

// void gesummv(long n, double alpha, double beta,
//              const double *A, const double *B,
//              double *tmp, const double *x, double *y)
// rdi = n, xmm0 = alpha, xmm1 = beta,
// rcx = A, r8 = B, r9 = tmp,
// 8(%rsp) = x, 16(%rsp) = y  (after return address)

gesummv:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $40, %rsp           // 32 for locals + 8 for alignment

    // Save arguments
    mov     %rdi, %r15          // n
    mov     %rcx, %r12          // A
    mov     %r8, %r13           // B
    mov     %r9, %r14           // tmp

    // x and y are at 16(%rbp) and 24(%rbp) because:
    //   original rsp+8 = return address, so rbp+8 = ret addr, rbp+16 = first stack arg, etc.
    mov     16(%rbp), %r10      // x
    mov     24(%rbp), %r11      // y

    // Save alpha and beta
    movsd   %xmm0, -8(%rbp)
    movsd   %xmm1, -16(%rbp)

    // Check small n
    cmp     $4, %r15
    jle     .Lscalar

    // Main vector loop for n >= 5
    xor     %ebx, %ebx          // i = 0
.Lrow_loop:
    // Compute row pointers:
    //   A_row = A + i*n; B_row = B + i*n
    mov     %r15, %rax
    imul    %rbx, %rax          // i*n
    lea     (%r12,%rax,8), %r8  // A_row
    lea     (%r13,%rax,8), %r9  // B_row

    // Initialize accumulators to zero
    vxorpd  %ymm0, %ymm0, %ymm0  // sumA
    vxorpd  %ymm1, %ymm1, %ymm1  // sumB

    // Vector dot product in blocks of 4
    xor     %ecx, %ecx          // j = 0
.Ldot_loop:
    vmovupd (%r8,%rcx,8), %ymm2   // A[i][j..j+3]
    vmovupd (%r9,%rcx,8), %ymm3   // B[i][j..j+3]
    vmovupd (%r10,%rcx,8), %ymm4  // x[j..j+3]
    vmulpd  %ymm4, %ymm2, %ymm2   // A*x
    vmulpd  %ymm4, %ymm3, %ymm3   // B*x
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    add     $4, %ecx
    cmp     %r15, %rcx
    jl      .Ldot_loop

    // Horizontal sum of sumA (ymm0) and sumB (ymm1)
    vextractf128 $1, %ymm0, %xmm5
    vaddpd  %xmm5, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0   // sumA

    vextractf128 $1, %ymm1, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm1
    vpermilpd $1, %xmm1, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1   // sumB

    // Handle remainder (n % 4)
    mov     %r15, %rax
    and     $3, %rax
    je      .Lno_rem
    mov     %r15, %rcx
    sub     %rax, %rcx           // start index = n - rem
.Lrem_loop:
    vmovsd  (%r8,%rcx,8), %xmm2
    vmovsd  (%r9,%rcx,8), %xmm3
    vmovsd  (%r10,%rcx,8), %xmm4
    vmulsd  %xmm4, %xmm2, %xmm2
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm1, %xmm1
    inc     %rcx
    cmp     %r15, %rcx
    jl      .Lrem_loop

.Lno_rem:
    // Store tmp[i]
    vmovsd  %xmm0, (%r14,%rbx,8)

    // Compute y[i] = alpha*tmp[i] + beta*sumB
    movsd   -8(%rbp), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm0
    movsd   -16(%rbp), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rbx,8)

    inc     %rbx
    cmp     %r15, %rbx
    jl      .Lrow_loop
    jmp     .Ldone

.Lscalar:
    // Scalar version for n <= 4
    xor     %ebx, %ebx          // i = 0
.Lscalar_row:
    mov     %r15, %rax
    imul    %rbx, %rax
    lea     (%r12,%rax,8), %r8
    lea     (%r13,%rax,8), %r9

    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    xor     %ecx, %ecx
.Lscalar_dot:
    vmovsd  (%r8,%rcx,8), %xmm2
    vmovsd  (%r9,%rcx,8), %xmm3
    vmovsd  (%r10,%rcx,8), %xmm4
    vmulsd  %xmm4, %xmm2, %xmm2
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm1, %xmm1
    inc     %ecx
    cmp     %r15, %rcx
    jl      .Lscalar_dot

    vmovsd  %xmm0, (%r14,%rbx,8)
    movsd   -8(%rbp), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm0
    movsd   -16(%rbp), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rbx,8)

    inc     %rbx
    cmp     %r15, %rbx
    jl      .Lscalar_row

.Ldone:
    add     $40, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   gesummv, .-gesummv
