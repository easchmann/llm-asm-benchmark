.globl bicg
.type bicg, @function
bicg:
    // Save callee-saved registers
    pushq   %r12
    pushq   %r13

    // Load 7th argument (r) from stack (after two pushes: 24(%rsp))
    movq    24(%rsp), %r10      // %r10 = r

    // Registers:
    // %rdi = m, %rsi = n, %rdx = A, %rcx = s, %r8 = q, %r9 = p, %r10 = r
    // %r11 = outer loop index i
    // %r12 = inner loop index j
    // %r13 = base address (A + i*m)

    // Zero s (size m)
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r12, %r12
.Lzero_s_vec:
    cmpq    %rdi, %r12
    jge     .Lzero_s_rem
    vmovupd %ymm0, (%rcx, %r12, 8)
    addq    $4, %r12
    jmp     .Lzero_s_vec
.Lzero_s_rem:
    cmpq    %rdi, %r12
    jge     .Lzero_q
    vmovsd  %xmm0, (%rcx, %r12, 8)
    incq    %r12
    jmp     .Lzero_s_rem

    // Zero q (size n)
.Lzero_q:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r12, %r12
.Lzero_q_vec:
    cmpq    %rsi, %r12
    jge     .Lzero_q_rem
    vmovupd %ymm0, (%r8, %r12, 8)
    addq    $4, %r12
    jmp     .Lzero_q_vec
.Lzero_q_rem:
    cmpq    %rsi, %r12
    jge     .Ls_compute
    vmovsd  %xmm0, (%r8, %r12, 8)
    incq    %r12
    jmp     .Lzero_q_rem

    // Compute s = A^T * r
.Ls_compute:
    xorq    %r11, %r11          // i = 0
.Ls_outer_loop:
    cmpq    %rsi, %r11
    jge     .Lq_compute

    // Load r[i] and broadcast
    vmovsd  (%r10, %r11, 8), %xmm1
    vbroadcastsd %xmm1, %ymm4   // %ymm4 = r_i

    // base = A + i*m
    movq    %r11, %r13
    imulq   %rdi, %r13
    addq    %rdx, %r13          // %r13 = A + i*m

    xorq    %r12, %r12          // j = 0
.Ls_inner_vec:
    cmpq    %rdi, %r12
    jge     .Ls_inner_rem

    vmovupd (%r13, %r12, 8), %ymm0      // load 4 elements of A row i
    vmulpd  %ymm4, %ymm0, %ymm1         // multiply by r_i
    vmovupd (%rcx, %r12, 8), %ymm2      // load s[j..j+3]
    vaddpd  %ymm1, %ymm2, %ymm2         // accumulate
    vmovupd %ymm2, (%rcx, %r12, 8)      // store back
    addq    $4, %r12
    jmp     .Ls_inner_vec

.Ls_inner_rem:
    cmpq    %rdi, %r12
    jge     .Ls_next_i
    // Scalar remainder
    vmovsd  (%r13, %r12, 8), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  (%rcx, %r12, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx, %r12, 8)
    incq    %r12
    jmp     .Ls_inner_rem

.Ls_next_i:
    incq    %r11
    jmp     .Ls_outer_loop

    // Compute q = A * p
.Lq_compute:
    xorq    %r11, %r11          // i = 0
.Lq_outer_loop:
    cmpq    %rsi, %r11
    jge     .Ldone

    // base = A + i*m
    movq    %r11, %r13
    imulq   %rdi, %r13
    addq    %rdx, %r13          // %r13 = A + i*m

    vxorpd  %ymm5, %ymm5, %ymm5   // vector accumulator
    vxorpd  %xmm6, %xmm6, %xmm6   // scalar remainder accumulator
    xorq    %r12, %r12            // j = 0

.Lq_inner_vec:
    cmpq    %rdi, %r12
    jge     .Lq_inner_rem

    vmovupd (%r13, %r12, 8), %ymm0      // A[i, j..j+3]
    vmovupd (%r9, %r12, 8), %ymm1       // p[j..j+3]
    vmulpd  %ymm0, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm5, %ymm5
    addq    $4, %r12
    jmp     .Lq_inner_vec

.Lq_inner_rem:
    cmpq    %rdi, %r12
    jge     .Lq_reduce

    vmovsd  (%r13, %r12, 8), %xmm0
    vmulsd  (%r9, %r12, 8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm6, %xmm6
    incq    %r12
    jmp     .Lq_inner_rem

.Lq_reduce:
    // Horizontal sum of %ymm5 (4 partial sums)
    vextractf128 $1, %ymm5, %xmm1
    vaddpd  %xmm1, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    // Add scalar remainder
    vaddsd  %xmm6, %xmm5, %xmm5
    // Store to q[i]
    vmovsd  %xmm5, (%r8, %r11, 8)

    incq    %r11
    jmp     .Lq_outer_loop

.Ldone:
    vzeroupper
    popq    %r13
    popq    %r12
    ret

.size bicg, .-bicg
