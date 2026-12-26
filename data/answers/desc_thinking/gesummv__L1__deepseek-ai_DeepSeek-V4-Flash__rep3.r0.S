    .text
    .globl  gesummv
    .type   gesummv, @function

// void gesummv(long n, double alpha, double beta,
//              const double *A, const double *B,
//              double *tmp, const double *x, double *y)
// rdi = n, rsi = alpha (low 64 bits of xmm0), rdx = beta (xmm1)
// rcx = A, r8 = B, r9 = tmp, 8(%rbp) = x, 16(%rbp) = y
gesummv:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp           // keep stack 16-byte aligned

    // Save alpha and beta in xmm registers (already there)
    movsd   %xmm0, -8(%rbp)    // store alpha in local stack slot
    movsd   %xmm1, -16(%rbp)   // store beta

    mov     %rdi, %r15         // n
    mov     %rcx, %r12         // A
    mov     %r8, %r13          // B
    mov     %r9, %r14          // tmp
    mov     16(%rbp), %r10     // x
    mov     24(%rbp), %r11     // y

    // Check if n is small (<= 4) – handle scalar
    cmp     $4, %r15
    jle     .Lsmall

    // Main vectorized loop (n >= 5)
    xor     %ebx, %ebx         // i = 0
.Lrow_loop:
    // For each i:
    //   tmp[i] = sum_j A[i][j] * x[j]
    //   y[i]   = sum_j B[i][j] * x[j]
    //   y[i]   = alpha*tmp[i] + beta*y[i]

    // Compute row pointers
    mov     %r12, %rax         // A_row = A + i*n
    imul    %r15, %rbx, %rcx   // i*n
    lea     (%rax,%rcx,8), %rax // A_row
    mov     %r13, %rdx
    lea     (%rdx,%rcx,8), %rdx // B_row

    // Initialize accumulators
    vxorpd  %ymm0, %ymm0, %ymm0   // sumA = 0
    vxorpd  %ymm1, %ymm1, %ymm1   // sumB = 0

    // Vectorized dot product (blocks of 4)
    xor     %ecx, %ecx         // j = 0
.Ldot_loop:
    vmovupd (%rax,%rcx,8), %ymm2   // A[i][j..j+3]
    vmovupd (%rdx,%rcx,8), %ymm3   // B[i][j..j+3]
    vmovupd (%r10,%rcx,8), %ymm4   // x[j..j+3]
    vmulpd  %ymm4, %ymm2, %ymm2    // A*x
    vmulpd  %ymm4, %ymm3, %ymm3    // B*x
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    add     $4, %ecx
    cmp     %r15, %rcx
    jl      .Ldot_loop

    // Horizontal sum of ymm0 and ymm1 -> ymm5, ymm6
    vextractf128 $1, %ymm0, %xmm5
    vaddpd  %xmm5, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0   // scalar sumA -> xmm0[0]

    vextractf128 $1, %ymm1, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm1
    vpermilpd $1, %xmm1, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1   // scalar sumB -> xmm1[0]

    // Handle remainder (n % 4)
    mov     %r15, %rax
    and     $3, %rax             // rem = n % 4
    je      .Lno_rem
    mov     %r15, %rcx
    sub     %rax, %rcx           // start = n - rem
.Lrem_loop:
    vmovsd  (%rax,%rcx,8), %xmm2   // A[i][j]
    vmovsd  (%rdx,%rcx,8), %xmm3   // B[i][j]
    vmovsd  (%r10,%rcx,8), %xmm4   // x[j]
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
    movsd   -8(%rbp), %xmm2    // alpha
    vmulsd  %xmm0, %xmm2, %xmm0
    movsd   -16(%rbp), %xmm2   // beta
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rbx,8)

    inc     %rbx
    cmp     %r15, %rbx
    jl      .Lrow_loop

    jmp     .Ldone

.Lsmall:
    // Scalar version for n <= 4
    xor     %ebx, %ebx         // i = 0
.Lsmall_row:
    mov     %r12, %rax
    imul    %r15, %rbx, %rcx
    lea     (%rax,%rcx,8), %rax
    mov     %r13, %rdx
    lea     (%rdx,%rcx,8), %rdx

    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    xor     %ecx, %ecx
.Lsmall_dot:
    vmovsd  (%rax,%rcx,8), %xmm2
    vmovsd  (%rdx,%rcx,8), %xmm3
    vmovsd  (%r10,%rcx,8), %xmm4
    vmulsd  %xmm4, %xmm2, %xmm2
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm1, %xmm1
    inc     %ecx
    cmp     %r15, %rcx
    jl      .Lsmall_dot

    vmovsd  %xmm0, (%r14,%rbx,8)
    movsd   -8(%rbp), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm0
    movsd   -16(%rbp), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rbx,8)

    inc     %rbx
    cmp     %r15, %rbx
    jl      .Lsmall_row

.Ldone:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   gesummv, .-gesummv
