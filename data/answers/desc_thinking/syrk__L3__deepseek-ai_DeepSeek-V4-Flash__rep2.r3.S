    .text
    .globl syrk
    .type syrk, @function

// void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
// rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
syrk:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    movq    %rdi, %r12          // r12 = n
    movq    %rsi, %r13          // r13 = m
    movq    %rdx, %r14          // r14 = C
    movq    %rcx, %r15          // r15 = A
    
    // Store alpha and beta
    movsd   %xmm0, %xmm14       // alpha
    movsd   %xmm1, %xmm15       // beta
    
    // If m < 4, use scalar version
    cmpq    $4, %r13
    jl      .Lscalar_init
    
    // Main vectorized version with 4-way unrolling in k
    xorl    %ebx, %ebx          // i = 0
    
.Lrow_loop:
    cmpq    %r12, %rbx
    jge     .Lfinish
    
    // j = 0
    xorl    %ecx, %ecx
    
.Lcol_loop:
    cmpq    %rbx, %rcx
    jg      .Lcol_next
    
    // Calculate addresses once
    movq    %rbx, %rax
    imulq   %r13, %rax          // i * m
    movq    %rcx, %r8
    imulq   %r13, %r8           // j * m
    
    // Initialize dot product accumulator
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    
    xorl    %edx, %edx          // k = 0
    
.Lk_loop:
    leaq    (%r15,%rax,8), %r9   // &A[i][k]
    leaq    (%r15,%r8,8), %r10   // &A[j][k]
    
    // Check remaining k count
    movq    %r13, %r11
    subq    %rdx, %r11          // remaining = m - k
    
    cmpq    $16, %r11
    jge     .Lprocess16
    cmpq    $4, %r11
    jge     .Lprocess4
    jmp     .Lscalar_rest
    
.Lprocess16:
    vmovupd (%r9), %ymm4
    vmovupd (%r10), %ymm5
    vmovupd 32(%r9), %ymm6
    vmovupd 32(%r10), %ymm7
    vmovupd 64(%r9), %ymm8
    vmovupd 64(%r10), %ymm9
    vmovupd 96(%r9), %ymm10
    vmovupd 96(%r10), %ymm11
    
    vmulpd  %ymm4, %ymm5, %ymm4
    vmulpd  %ymm6, %ymm7, %ymm6
    vmulpd  %ymm8, %ymm9, %ymm8
    vmulpd  %ymm10, %ymm11, %ymm10
    
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm6, %ymm1, %ymm1
    vaddpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm10, %ymm3, %ymm3
    
    addq    $16, %rdx
    addq    $128, %rax
    addq    $128, %r8
    jmp     .Lk_loop
    
.Lprocess4:
    vmovupd (%r9), %ymm4
    vmovupd (%r10), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    
    addq    $4, %rdx
    addq    $32, %rax
    addq    $32, %r8
    jmp     .Lk_loop
    
.Lscalar_rest:
    // Handle remaining scalar elements
    cmpq    %r13, %rdx
    jge     .Lk_done
    
    leaq    (%r15,%rax,8), %r9
    leaq    (%r15,%r8,8), %r10
    movsd   (%r9), %xmm4
    movsd   (%r10), %xmm5
    mulsd   %xmm4, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    
    incq    %rdx
    addq    $8, %rax
    addq    $8, %r8
    jmp     .Lscalar_rest
    
.Lk_done:
    // Sum the 4 accumulators vertically
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    
    // Horizontal sum of ymm0 (4 doubles)
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    
    // ymm0 now contains sum in both lanes[0]
    vmovddup %ymm0, %ymm0
    
    // Compute C[i][j] = alpha * dot + beta * C[i][j]
    movq    %rbx, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    leaq    (%r14,%rax,8), %r8
    
    // alpha * dot
    vbroadcastsd %xmm14, %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    
    // beta * C[i][j]
    movsd   (%r8), %xmm4
    mulsd   %xmm15, %xmm4
    
    // Add and store
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8)
    
.Lcol_next:
    incq    %rcx
    jmp     .Lcol_loop
    
.Lcol_done:
    incq    %rbx
    jmp     .Lrow_loop
    
.Lscalar_init:
    // Scalar version for small m
    xorl    %ebx, %ebx
    
.Ls_row_loop:
    cmpq    %r12, %rbx
    jge     .Lfinish
    
    xorl    %ecx, %ecx
    
.Ls_col_loop:
    cmpq    %rbx, %rcx
    jg      .Ls_col_next
    
    xorpd   %xmm2, %xmm2
    xorl    %edx, %edx
    
.Ls_k_loop:
    cmpq    %r13, %rdx
    jge     .Ls_k_done
    
    movq    %rbx, %rax
    imulq   %r13, %rax
    addq    %rdx, %rax
    leaq    (%r15,%rax,8), %r8
    movsd   (%r8), %xmm3
    
    movq    %rcx, %rax
    imulq   %r13, %rax
    addq    %rdx, %rax
    leaq    (%r15,%rax,8), %r9
    movsd   (%r9), %xmm4
    
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2
    
    incq    %rdx
    jmp     .Ls_k_loop
    
.Ls_k_done:
    movq    %rbx, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    leaq    (%r14,%rax,8), %r8
    
    movsd   (%r8), %xmm5
    mulsd   %xmm15, %xmm5
    mulsd   %xmm14, %xmm2
    addsd   %xmm2, %xmm5
    movsd   %xmm5, (%r8)
    
.Ls_col_next:
    incq    %rcx
    jmp     .Ls_col_loop
    
.Ls_col_done:
    incq    %rbx
    jmp     .Ls_row_loop
    
.Lfinish:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size syrk, .-syrk
