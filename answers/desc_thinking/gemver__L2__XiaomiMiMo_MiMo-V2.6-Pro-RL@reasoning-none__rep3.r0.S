//void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)

.globl gemver

// Arguments:
// n: rdi
// alpha: xmm0
// beta: xmm1
// A: rsi
// u1: rdx
// v1: rcx
// u2: r8
// v2: r9
// w: r10 (stack)
// x: r11 (stack)
// y: r12 (stack)
// z: r13 (stack)

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    subq    $8, %rsp // alignment

    // Load stack arguments
    movq    16(%rbp), %r10  // w
    movq    24(%rbp), %r11  // x
    movq    32(%rbp), %r12  // y
    movq    40(%rbp), %r13  // z
    
    // Store alpha and beta
    vmovsd  %xmm0, -24(%rbp) // alpha
    vmovsd  %xmm1, -32(%rbp) // beta

    // --- Step 1: A = A + u1 v1^T + u2 v2^T ---
    movq    %rdi, %rbx // i = n
.loop_i_step1:
    decq    %rbx
    js      .end_loop_i_step1

    // Load u1[i], u2[i]
    vmovsd  (%rdx, %rbx, 8), %xmm0
    vmovsd  (%r8, %rbx, 8), %xmm7
    vmovsd  %xmm7, -40(%rbp) // u2[i]

    // Broadcast u1[i] and u2[i]
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm7, %ymm1

    movq    %rsi, %rax
    imulq   %rdi, %rax
    leaq    (%rsi, %rax, 8), %r14 // &A[i*n]
    leaq    (%r14, %rdi, 8), %r15 // &A[i*n + n]

    movq    %rcx, %r15 // v1
    movq    %r9, %r13  // v2

    movq    %rdi, %r12 // j = n
    movq    %r12, %r10 // j_copy
    
    // Handle remainder
    movq    %rdi, %rax
    andq    $3, %rax
    cmpq    $0, %rax
    je      .step1_vec_start

.step1_scalar:
    decq    %r12
    js      .end_loop_i_step1
    vmovsd  (%r15, %r12, 8), %xmm2 // v1[j]
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  (%r14, %r12, 8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r14, %r12, 8)
    
    vmovsd  (%r13, %r12, 8), %xmm3 // v2[j]
    vmulsd  %xmm7, %xmm3, %xmm3
    vaddsd  (%r14, %r12, 8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r14, %r12, 8)
    
    decq    %rax
    jnz     .step1_scalar
    
    // reload u2[i]
    vmovsd  -40(%rbp), %xmm7
    vmovapd %ymm0, %ymm1 // u1[i] -> ymm0
    vbroadcastsd %xmm7, %ymm1 // u2[i] -> ymm1
    
    jmp     .step1_vec

.step1_vec_start:
    // Reload broadcast
    vmovapd %ymm0, %ymm2 // u1[i]
    vmovapd %ymm1, %ymm3 // u2[i]
    
.step1_vec:
    cmpq    $0, %r12
    je      .end_loop_i_step1
    subq    $4, %r12
    
    vmovupd (%r15, %r12, 8), %ymm4 // v1[j:j+3]
    vmulpd  %ymm0, %ymm4, %ymm4
    
    vmovupd (%r13, %r12, 8), %ymm5 // v2[j:j+3]
    vmulpd  %ymm7, %ymm5, %ymm5
    
    vaddpd  (%r14, %r12, 8), %ymm4, %ymm4
    vaddpd  %ymm5, %ymm4, %ymm4
    
    vmovupd %ymm4, (%r14, %r12, 8)
    
    cmpq    $4, %r12
    jge     .step1_vec
    
    cmpq    $0, %r12
    je      .end_loop_i_step1
    jmp     .step1_scalar

.end_loop_i_step1:
    jmp     .step2_init

// --- Step 2: x = x + beta A^T y + z ---

.step2_init:
    vmovsd  -32(%rbp), %xmm1 // beta
    movq    32(%rbp), %r12   // y
    movq    24(%rbp), %r11   // x
    movq    40(%rbp), %r13   // z
    
    movq    %rdi, %rbx // j = n
.loop_j_step2:
    decq    %rbx
    js      .end_loop_j_step2
    
    // acc = 0
    vxorpd  %ymm2, %ymm2, %ymm2
    vmovaps %ymm2, %ymm3
    
    movq    %rsi, %r14 // A
    movq    %rdi, %r15 // i = n
    
    movq    %rdi, %rax
    andq    $3, %rax
    cmpq    $0, %rax
    je      .step2_vec
    
.step2_scalar:
    decq    %r15
    js      .step2_reduce
    
    // r14 points to A[i*n]
    movq    %rdi, %r10
    imulq   %r15, %r10
    leaq    (%r14, %r10, 8), %r10 // &A[i*n]
    
    vmovsd  (%r10, %rbx, 8), %xmm0 // A[i][j]
    vmulsd  (%r12, %r15, 8), %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm2
    
    decq    %rax
    jnz     .step2_scalar
    jmp     .step2_vec

.step2_vec:
    cmpq    $0, %r15
    je      .step2_reduce
    
    subq    $4, %r15
    
    movq    %rdi, %r10
    imulq   %r15, %r10
    leaq    (%r14, %r10, 8), %r10 // &A[i*n]
    
    vmovsd  (%r10, %rbx, 8), %xmm0 // A[i][j]
    vbroadcastsd %xmm0, %ymm0
    
    vmovupd (%r12, %r15, 8), %ymm1 // y[i:i+3]
    vmulpd  %ymm0, %ymm1, %ymm1
    
    vaddpd  %ymm1, %ymm2, %ymm2
    
    cmpq    $4, %r15
    jge     .step2_vec
    
    cmpq    $0, %r15
    je      .step2_reduce
    jmp     .step2_scalar

.step2_reduce:
    vaddpd  %ymm3, %ymm2, %ymm2
    vhaddpd %ymm2, %ymm2, %ymm2
    vaddsd  %xmm2, %xmm3, %xmm2 // Correctly sum high/low of ymm3? No.
    // Manual reduce
    vextractf128 $1, %ymm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    
    // acc = sum
    vmulsd  %xmm1, %xmm2, %xmm2 // beta * acc
    vaddsd  (%r13, %rbx, 8), %xmm2, %xmm2 // + z[j]
    vaddsd  (%r11, %rbx, 8), %xmm2, %xmm2 // + x[j]
    vmovsd  %xmm2, (%r11, %rbx, 8)
    
    jmp     .loop_j_step2

.end_loop_j_step2:
    jmp     .step3_init

// --- Step 3: w = w + alpha A x ---

.step3_init:
    vmovsd  -24(%rbp), %xmm1 // alpha
    movq    24(%rbp), %r11   // x
    movq    16(%rbp), %r10   // w
    
    movq    %rdi, %rbx // i = n
.loop_i_step3:
    decq    %rbx
    js      .done
    
    // acc = 0
    vxorpd  %ymm2, %ymm2, %ymm2
    vmovaps %ymm2, %ymm3
    
    movq    %rsi, %r14 // A
    movq    %rdi, %r15 // j = n
    
    movq    %rdi, %rax
    andq    $3, %rax
    cmpq    $0, %rax
    je      .step3_vec

.step3_scalar:
    decq    %r15
    js      .step3_reduce
    
    movq    %rdi, %r13
    imulq   %rbx, %r13
    leaq    (%r14, %r13, 8), %r13 // &A[i*n]
    
    vmovsd  (%r13, %r15, 8), %xmm0 // A[i][j]
    vmulsd  (%r11, %r15, 8), %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm2
    
    decq    %rax
    jnz     .step3_scalar
    jmp     .step3_vec

.step3_vec:
    cmpq    $0, %r15
    je      .step3_reduce
    
    subq    $4, %r15
    
    movq    %rdi, %r13
    imulq   %rbx, %r13
    leaq    (%r14, %r13, 8), %r13 // &A[i*n]
    
    vmovupd (%r13, %r15, 8), %ymm0 // A[i][j:j+3]
    
    vmovupd (%r11, %r15, 8), %ymm4 // x[j:j+3]
    vmulpd  %ymm0, %ymm4, %ymm4
    
    vaddpd  %ymm4, %ymm2, %ymm2
    
    cmpq    $4, %r15
    jge     .step3_vec
    
    cmpq    $0, %r15
    je      .step3_reduce
    jmp     .step3_scalar

.step3_reduce:
    vaddpd  %ymm3, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    
    vmulsd  %xmm1, %xmm2, %xmm2 // alpha * acc
    vaddsd  (%r10, %rbx, 8), %xmm2, %xmm2 // + w[i]
    vmovsd  %xmm2, (%r10, %rbx, 8)
    
    jmp     .loop_i_step3

.done:
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
