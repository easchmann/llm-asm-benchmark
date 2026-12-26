.globl mm2
.type mm2, @function
mm2:
    // Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Load stack arguments (B, C, D) - after 6 pushes, original RSP is at 48(%rsp)
    movq    56(%rsp), %r10      // B
    movq    64(%rsp), %r11      // C
    movq    72(%rsp), %r12      // D

    // Move integer arguments to callee-saved registers
    movq    %rdi, %r13          // ni
    movq    %rsi, %r14          // nj
    movq    %rdx, %r15          // nk
    movq    %rcx, %rbx          // nl

    // Save FP arguments to callee-saved XMM registers
    vmovsd  %xmm0, %xmm8        // alpha
    vmovsd  %xmm1, %xmm9        // beta

    // Save base pointers
    movq    %r8, %rbp           // tmp
    movq    %r9, %r9            // A (already in r9)
    // r10 = B, r11 = C, r12 = D already set

    // ----------------------------------------------------------------------
    // Phase 1: tmp = alpha * (A * B)
    // Loop i over rows of A (0 .. ni-1)
    // ----------------------------------------------------------------------
    xorq    %rdi, %rdi          // i = 0
.L_i_loop:
    cmpq    %r13, %rdi
    jge     .L_i_loop_end

    // tmp_row = tmp + i * nj * 8
    movq    %rdi, %rax
    imulq   %r14, %rax
    leaq    (%rbp,%rax,8), %rax     // %rax = tmp_row

    // A_row = A + i * nk * 8
    movq    %rdi, %rdx
    imulq   %r15, %rdx
    leaq    (%r9,%rdx,8), %rdx      // %rdx = A_row

    // Zero tmp_row (length nj)
    movq    %r14, %rcx
    andq    $-4, %rcx               // nj_vec = nj & ~3
    xorq    %r8, %r8                // j = 0
    vxorpd  %ymm0, %ymm0, %ymm0
.L_zero_vec:
    cmpq    %rcx, %r8
    jge     .L_zero_vec_end
    vmovupd %ymm0, (%rax,%r8,8)
    addq    $4, %r8
    jmp     .L_zero_vec
.L_zero_vec_end:
.L_zero_scalar:
    cmpq    %r14, %r8
    jge     .L_zero_end
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax,%r8,8)
    incq    %r8
    jmp     .L_zero_scalar
.L_zero_end:

    // k loop (0 .. nk-1)
    xorq    %rsi, %rsi              // k = 0
.L_k_loop:
    cmpq    %r15, %rsi
    jge     .L_k_loop_end

    // Load a = A_row[k] and broadcast to YMM
    vmovsd  (%rdx,%rsi,8), %xmm0
    vbroadcastsd %xmm0, %ymm1       // %ymm1 = a

    // B_row = B + k * nj * 8
    movq    %rsi, %rcx
    imulq   %r14, %rcx
    leaq    (%r10,%rcx,8), %rcx     // %rcx = B_row

    // j loop vectorized (step 4)
    movq    %r14, %rdx
    andq    $-4, %rdx               // nj_vec
    xorq    %r8, %r8                // j = 0
.L_j_vec:
    cmpq    %rdx, %r8
    jge     .L_j_vec_end
    vmovupd (%rax,%r8,8), %ymm0     // load tmp_vec
    vmovupd (%rcx,%r8,8), %ymm2     // load B_vec
    vfmadd231pd %ymm1, %ymm2, %ymm0 // tmp_vec += a * B_vec
    vmovupd %ymm0, (%rax,%r8,8)     // store tmp_vec
    addq    $4, %r8
    jmp     .L_j_vec
.L_j_vec_end:
    // scalar remainder
.L_j_scalar:
    cmpq    %r14, %r8
    jge     .L_j_end
    vmovsd  (%rax,%r8,8), %xmm0
    vmulsd  (%rcx,%r8,8), %xmm1, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax,%r8,8)
    incq    %r8
    jmp     .L_j_scalar
.L_j_end:

    incq    %rsi
    jmp     .L_k_loop
.L_k_loop_end:

    // Scale tmp_row by alpha
    vbroadcastsd %xmm8, %ymm1       // broadcast alpha
    movq    %r14, %rcx
    andq    $-4, %rcx
    xorq    %r8, %r8
.L_scale_vec:
    cmpq    %rcx, %r8
    jge     .L_scale_vec_end
    vmovupd (%rax,%r8,8), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rax,%r8,8)
    addq    $4, %r8
    jmp     .L_scale_vec
.L_scale_vec_end:
.L_scale_scalar:
    cmpq    %r14, %r8
    jge     .L_scale_end
    vmovsd  (%rax,%r8,8), %xmm0
    vmulsd  %xmm8, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax,%r8,8)
    incq    %r8
    jmp     .L_scale_scalar
.L_scale_end:

    incq    %rdi
    jmp     .L_i_loop
.L_i_loop_end:

    // ----------------------------------------------------------------------
    // Phase 2: D = beta * D + tmp * C
    // First scale D by beta (flat loop over ni*nl elements)
    // ----------------------------------------------------------------------
    movq    %r13, %rax
    imulq   %rbx, %rax              // total elements = ni * nl
    vbroadcastsd %xmm9, %ymm1       // broadcast beta
    xorq    %rdi, %rdi              // linear index
.L_scaleD_vec:
    cmpq    %rax, %rdi
    jge     .L_scaleD_vec_end
    leaq    4(%rdi), %rsi
    cmpq    %rax, %rsi
    jg      .L_scaleD_scalar
    vmovupd (%r12,%rdi,8), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%rdi,8)
    addq    $4, %rdi
    jmp     .L_scaleD_vec
.L_scaleD_scalar:
    vmovsd  (%r12,%rdi,8), %xmm0
    vmulsd  %xmm9, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%rdi,8)
    incq    %rdi
    jmp     .L_scaleD_vec
.L_scaleD_vec_end:

    // Now accumulate tmp * C into D
    // Loop i over rows of tmp (0 .. ni-1)
    xorq    %rdi, %rdi              // i = 0
.L_i_loop2:
    cmpq    %r13, %rdi
    jge     .L_i_loop2_end

    // D_row = D + i * nl * 8
    movq    %rdi, %rax
    imulq   %rbx, %rax
    leaq    (%r12,%rax,8), %rax     // %rax = D_row

    // tmp_row = tmp + i * nj * 8
    movq    %rdi, %rdx
    imulq   %r14, %rdx
    leaq    (%rbp,%rdx,8), %rdx     // %rdx = tmp_row

    // Loop j over columns of tmp (0 .. nj-1)
    xorq    %rsi, %rsi              // j = 0
.L_j_loop2:
    cmpq    %r14, %rsi
    jge     .L_j_loop2_end

    // Load t = tmp_row[j] and broadcast
    vmovsd  (%rdx,%rsi,8), %xmm0
    vbroadcastsd %xmm0, %ymm2       // %ymm2 = t

    // C_row = C + j * nl * 8
    movq    %rsi, %rcx
    imulq   %rbx, %rcx
    leaq    (%r11,%rcx,8), %rcx     // %rcx = C_row

    // l loop vectorized (step 4)
    movq    %rbx, %r8
    andq    $-4, %r8                // nl_vec
    xorq    %r9, %r9                // l = 0
.L_l_vec:
    cmpq    %r8, %r9
    jge     .L_l_vec_end
    vmovupd (%rax,%r9,8), %ymm0     // load D_vec
    vmovupd (%rcx,%r9,8), %ymm1     // load C_vec
    vfmadd231pd %ymm2, %ymm1, %ymm0 // D_vec += t * C_vec
    vmovupd %ymm0, (%rax,%r9,8)     // store D_vec
    addq    $4, %r9
    jmp     .L_l_vec
.L_l_vec_end:
    // scalar remainder
.L_l_scalar:
    cmpq    %rbx, %r9
    jge     .L_l_end
    vmovsd  (%rax,%r9,8), %xmm0
    vmulsd  (%rcx,%r9,8), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax,%r9,8)
    incq    %r9
    jmp     .L_l_scalar
.L_l_end:

    incq    %rsi
    jmp     .L_j_loop2
.L_j_loop2_end:

    incq    %rdi
    jmp     .L_i_loop2
.L_i_loop2_end:

    // Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm2, .-mm2
