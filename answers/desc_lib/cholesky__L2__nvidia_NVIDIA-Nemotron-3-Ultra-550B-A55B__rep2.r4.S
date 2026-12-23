.section .text
.globl cholesky
.type cholesky, @function
cholesky:
    // Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Arguments: rdi = n, rsi = A
    movq    %rdi, %rbx            // %rbx = n
    movq    %rsi, %r12            // %r12 = A (base pointer)

    // Precompute n*8 (row stride in bytes)
    movq    %rbx, %r10
    salq    $3, %r10              // %r10 = n * 8

    xorq    %r13, %r13            // %r13 = j = 0

.L_outer_loop:
    cmpq    %rbx, %r13
    jge     .L_success            // if j >= n, success

    // row_j_start = A + j * n*8
    movq    %r13, %rax
    imulq   %r10, %rax
    leaq    (%r12,%rax), %r9      // %r9 = row_j_start

    // j*8 offset for column access
    movq    %r13, %r11
    salq    $3, %r11              // %r11 = j * 8

    movq    %r13, %r14            // %r14 = i = j

.L_i_loop:
    cmpq    %rbx, %r14
    jge     .L_next_j             // if i >= n, done with column j

    // row_i_start = A + i * n*8
    movq    %r14, %rax
    imulq   %r10, %rax
    leaq    (%r12,%rax), %r15     // %r15 = row_i_start

    // Address of A[i,j] = row_i_start + j*8
    leaq    (%r15,%r11,1), %rcx

    // Load original A[i,j] into xmm0 (accumulator)
    vmovsd  (%rcx), %xmm0

    // Zero vector accumulator for dot product
    vxorpd  %ymm1, %ymm1, %ymm1
    xorq    %r8, %r8              // k = 0

    // Vectorized dot product over k = 0 .. j-1 (step 4)
    testq   %r13, %r13
    jz      .L_after_dot          // if j == 0, skip dot product

.L_k_loop:
    leaq    4(%r8), %rax
    cmpq    %r13, %rax
    jg      .L_k_remainder        // not enough for a full vector (4 doubles)

    vmovupd (%r15,%r8,8), %ymm2   // L[i, k..k+3]
    vmovupd (%r9,%r8,8),  %ymm3   // L[j, k..k+3]
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %r8
    jmp     .L_k_loop

.L_k_remainder:
    cmpq    %r13, %r8
    jge     .L_after_dot
    vmovsd  (%r15,%r8,8), %xmm2
    vmovsd  (%r9,%r8,8),  %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %r8
    jmp     .L_k_remainder

.L_after_dot:
    // Reduce ymm1 (4 doubles) to scalar and add to xmm0
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    // Check if diagonal (i == j)
    cmpq    %r13, %r14
    jne     .L_off_diagonal

    // Diagonal element: check positive definiteness
    vxorpd  %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0
    jbe     .L_not_pd             // sum <= 0 or NaN

    // Compute sqrt and store L[j,j]
    vsqrtsd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx)         // A[j,j] = sqrt(sum)
    vmovapd %xmm0, %xmm4          // save L[j,j] in xmm4 for division
    jmp     .L_next_i

.L_off_diagonal:
    // Off-diagonal: divide by L[j,j] (in xmm4)
    vdivsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx)         // A[i,j] = sum / L[j,j]

.L_next_i:
    incq    %r14                  // i++
    jmp     .L_i_loop

.L_next_j:
    incq    %r13                  // j++
    jmp     .L_outer_loop

.L_success:
    xorq    %rax, %rax            // return 0
    jmp     .L_epilogue

.L_not_pd:
    movq    %r13, %rax
    incq    %rax                  // return j+1

.L_epilogue:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size cholesky, .-cholesky
