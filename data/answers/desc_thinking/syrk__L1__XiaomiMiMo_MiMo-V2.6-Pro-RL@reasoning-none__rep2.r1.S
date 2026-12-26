    .text
    .globl syrk
    .type syrk, @function

syrk:
    // Arguments: n=%rdi, m=%rsi, alpha=%xmm0, beta=%xmm1, C=%rdx, A=%rcx
    // System V ABI: %rdi=n, %rsi=m, %xmm0=alpha, %xmm1=beta, %rdx=C, %rcx=A

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Save C and A base pointers in callee-saved registers
    movq    %rdx, %r8               // r8 = C base
    movq    %rcx, %r9               // r9 = A base

    // Store n, m in callee-saved registers
    movq    %rdi, %r12              // r12 = n
    movq    %rsi, %r13              // r13 = m

    // Broadcast alpha and beta
    vbroadcastsd %xmm0, %ymm14      // alpha in all 4 doubles of ymm14
    vbroadcastsd %xmm1, %ymm15      // beta  in all 4 doubles of ymm15

    // Outer loop: i = 0 .. n-1
    xorq    %rbx, %rbx              // rbx = i = 0

.L_i_loop:
    cmpq    %r12, %rbx
    jge     .L_exit

    // Compute row pointers for row i
    // A[i][0] = A + i*m*8 = r9 + i*m*8
    movq    %rbx, %rax
    imulq   %r13, %rax              // rax = i*m
    leaq    (%r9, %rax, 8), %r14    // r14 = &A[i][0]

    // C[i][0] = C + i*n*8 = r8 + i*n*8
    movq    %rbx, %rax
    imulq   %r12, %rax              // rax = i*n
    leaq    (%r8, %rax, 8), %r15    // r15 = &C[i][0]

    // Inner loop: j = 0 .. i
    xorq    %rbp, %rbp              // rbp = j = 0

.L_j_loop:
    // Check if j > i, if so next row
    cmpq    %rbx, %rbp
    jg      .L_i_next

    // Check if j+3 <= i (i.e., i-j >= 3) for 4-column processing
    movq    %rbx, %rax
    subq    %rbp, %rax              // rax = i - j
    cmpq    $3, %rax
    jl      .L_single_column        // Not enough columns for 4-wide block

    // --- 4-Column Block ---
    
    // Compute A[j], A[j+1], A[j+2], A[j+3]
    // Row stride for A is m*8
    movq    %r13, %rcx
    shlq    $3, %rcx                // rcx = m*8 (A row stride in bytes)

    movq    %rbp, %rax
    imulq   %r13, %rax
    leaq    (%r9, %rax, 8), %rdx    // rdx = &A[j][0]

    movq    %rdx, -8(%rsp)          // Save &A[j] (just temporarily on stack, adjust later)
    // Actually we won't use stack here; just registers rdx, and compute the rest.

    // rdx  = &A[j]
    // rax  = &A[j+1] = rdx + (m*8)
    // rsi  = &A[j+2] = rax + (m*8)
    // rdi  = &A[j+3] = rsi + (m*8)

    leaq    (%rdx, %rcx), %rax      // rax = &A[j+1]
    leaq    (%rax, %rcx), %rsi      // rsi = &A[j+2]
    leaq    (%rsi, %rcx), %rdi      // rdi = &A[j+3]

    // Initialize accumulators
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    // k loop counter
    xorq    %rcx, %rcx              // rcx = k = 0
    movq    %r13, %r8               // r8 = m (copy for vector loop count)
    shrq    $2, %r8                 // r8 = m / 4

    // Check if even one vector iteration possible
    testq   %r8, %r8
    jz      .L_4col_rem

.L_4col_vec_loop:
    vmovupd (%r14, %rcx, 8), %ymm4      // A[i][k..k+3]

    vmovupd (%rdx, %rcx, 8), %ymm5      // A[j][k..k+3]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0

    vmovupd (%rax, %rcx, 8), %ymm5      // A[j+1][k..k+3]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    vmovupd (%rsi, %rcx, 8), %ymm5      // A[j+2][k..k+3]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovupd (%rdi, %rcx, 8), %ymm5      // A[j+3][k..k+3]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $4, %rcx
    decq    %r8
    jnz     .L_4col_vec_loop

.L_4col_rem:
    // Remaining tail (m & 3)
    movq    %r13, %r8
    andq    $3, %r8
    jz      .L_4col_reduce

.L_4col_rem_loop:
    vmovsd  (%r14, %rcx, 8), %xmm4

    vmovsd  (%rdx, %rcx, 8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0

    vmovsd  (%rax, %rcx, 8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1

    vmovsd  (%rsi, %rcx, 8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    vmovsd  (%rdi, %rcx, 8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    incq    %rcx
    decq    %r8
    jnz     .L_4col_rem_loop

.L_4col_reduce:
    // Horizontal reduce ymm0, ymm1, ymm2, ymm3 -> xmm0, xmm1, xmm2, xmm3 (sum over all 4 lanes)

    // ymm0
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vunpcklpd %xmm0, %xmm0, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    // ymm1
    vextractf128 $1, %ymm1, %xmm4
    vaddpd  %xmm4, %xmm1, %xmm1
    vunpcklpd %xmm1, %xmm1, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1

    // ymm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpcklpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    // ymm3
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vunpcklpd %xmm3, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    // Update C[i][j .. j+3]
    leaq    (%r15, %rbp, 8), %rcx   // rcx = &C[i][j]

    vmovsd  0(%rcx), %xmm5
    vmulsd  %xmm15, %xmm5, %xmm5
    vmulsd  %xmm14, %xmm0, %xmm0
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%rcx)

    vmovsd  8(%rcx), %xmm5
    vmulsd  %xmm15, %xmm5, %xmm5
    vmulsd  %xmm14, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1
    vmovsd  %xmm1, 8(%rcx)

    vmovsd  16(%rcx), %xmm5
    vmulsd  %xmm15, %xmm5, %xmm5
    vmulsd  %xmm14, %xmm2, %xmm2
    vaddsd  %xmm5, %xmm2, %xmm2
    vmovsd  %xmm2, 16(%rcx)

    vmovsd  24(%rcx), %xmm5
    vmulsd  %xmm15, %xmm5, %xmm5
    vmulsd  %xmm14, %xmm3, %xmm3
    vaddsd  %xmm5, %xmm3, %xmm3
    vmovsd  %xmm3, 24(%rcx)

    addq    $4, %rbp
    jmp     .L_j_loop

.L_single_column:
    // Handle 1 column at a time (scalar check if j <= i)
    
.L_s_col_loop:
    cmpq    %rbx, %rbp
    jg      .L_i_next

    // Compute &A[j]
    movq    %rbp, %rax
    imulq   %r13, %rax
    leaq    (%r9, %rax, 8), %rsi    // rsi = &A[j][0]

    // Compute dot product
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rcx, %rcx
    movq    %r13, %rdi
    shrq    $2, %rdi                // rdi = m / 4
    jz      .L_s_rem

.L_s_vec_loop:
    vmovupd (%r14, %rcx, 8), %ymm4
    vmovupd (%rsi, %rcx, 8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    addq    $4, %rcx
    decq    %rdi
    jnz     .L_s_vec_loop

.L_s_rem:
    movq    %r13, %rdi
    andq    $3, %rdi
    jz      .L_s_reduce

.L_s_rem_loop:
    vmovsd  (%r14, %rcx, 8), %xmm4
    vmovsd  (%rsi, %rcx, 8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    incq    %rcx
    decq    %rdi
    jnz     .L_s_rem_loop

.L_s_reduce:
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vunpcklpd %xmm0, %xmm0, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    // Update C[i][j]
    leaq    (%r15, %rbp, 8), %rsi
    vmovsd  (%rsi), %xmm5
    vmulsd  %xmm15, %xmm5, %xmm5
    vmulsd  %xmm14, %xmm0, %xmm0
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)

    incq    %rbp
    jmp     .L_j_loop

.L_i_next:
    incq    %rbx
    jmp     .L_i_loop

.L_exit:
    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size syrk, .-syrk
