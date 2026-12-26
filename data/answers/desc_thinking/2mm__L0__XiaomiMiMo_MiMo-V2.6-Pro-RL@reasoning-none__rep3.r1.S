    .text
    .globl mm2
    .type mm2, @function
mm2:
    // Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    // 6 pushes total (rbp + rbx,r12,r13,r14,r15). ret address is 8 bytes.
    // At function entry, rsp is 8 mod 16 (ret addr). After push rbp: 16-aligned.
    // After 5 more pushes: 56 bytes from aligned position = still 8 mod 16 from 16-aligned.
    // We need 16-byte alignment for vmovupd? Actually vmovupd doesn't require it.
    // But let's keep it clean. We have no stack allocation needed since we keep
    // all our variables in callee-saved registers.
    
    // Function args:
    //   rdi = ni, rsi = nj, rdx = nk, rcx = nl
    //   xmm0 = alpha, xmm1 = beta
    //   stack: tmp, A, B, C, D (in that order, at rbp+16, rbp+24, rbp+32, rbp+40, rbp+48)
    
    // Load pointer args from stack
    movq    16(%rbp), %r15        // r15 = tmp
    movq    24(%rbp), %r14        // r14 = A
    movq    32(%rbp), %r13        // r13 = B
    movq    40(%rbp), %r12        // r12 = C
    movq    48(%rbp), %rbx        // rbx = D
    
    // Broadcast alpha and beta to ymm registers
    vbroadcastsd %xmm0, %ymm15    // ymm15 = alpha
    vbroadcastsd %xmm1, %ymm14    // ymm14 = beta
    
    // We'll keep ni, nj, nk, nl in callee-saved registers too.
    // Currently used: rbx=D, r12=C, r13=B, r14=A, r15=tmp
    // Need more registers for ni, nj, nk, nl. We'll use r8-r11 and rsi/rdi/rdx/rcx
    // but those are caller-saved so they can be clobbered by our code freely.
    // But we need to preserve ni, nj, nk, nl across both loops.
    // Solution: store them in callee-saved registers we have:
    // Actually we need 8 callee-saved regs total (5 pointers + 4 sizes = 9).
    // We only have 6 callee-saved (rbx, rbp, r12-r15). Not enough.
    // Solution: store sizes on stack. We have stack space.
    
    // Let's allocate 16 bytes on stack for ni and nj. k and nl we'll keep in regs.
    // Actually let's just store all 4 sizes on the stack at known offsets.
    // We'll use rsp-relative addressing for these.
    
    subq    $32, %rsp             // allocate space for ni, nj, nk, nl
    movq    %rdi, (%rsp)          // ni
    movq    %rsi, 8(%rsp)         // nj
    movq    %rdx, 16(%rsp)        // nk
    movq    %rcx, 24(%rsp)        // nl
    
    // ============================================================
    // Loop 1: tmp[i*nj + j] = alpha * sum_k A[i*nk+k] * B[k*nj+j]
    // ============================================================
    
    xorq    %r8, %r8              // r8 = i
.Li1:
    cmpq    (%rsp), %r8           // r8 < ni?
    jge     .Li1_end
    
    // Compute A_row = A + i*nk*8
    movq    16(%rsp), %rax        // rax = nk
    imulq   %r8, %rax             // rax = i*nk
    leaq    (%r14, %rax, 8), %r10 // r10 = &A[i][0]
    
    // Compute tmp_row = tmp + i*nj*8
    movq    8(%rsp), %rax         // rax = nj
    imulq   %r8, %rax             // rax = i*nj
    leaq    (%r15, %rax, 8), %r11 // r11 = &tmp[i][0]
    
    xorq    %rcx, %rcx            // rcx = j
.Lj1:
    cmpq    8(%rsp), %rcx         // rcx < nj?
    jge     .Lj1_end
    
    // Check remaining = nj - j
    movq    8(%rsp), %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      .Lj1_scalar
    
    // Vectorized: process 4 columns at a time
    vxorpd  %ymm0, %ymm0, %ymm0   // acc = 0.0
    
    xorq    %rdx, %rdx            // rdx = k
.Lk1_vec:
    cmpq    16(%rsp), %rdx        // rdx < nk?
    jge     .Lk1_vec_end
    
    // Load A[i][k], broadcast to ymm
    vmovsd  (%r10, %rdx, 8), %xmm1
    vbroadcastsd %xmm1, %ymm2
    
    // Load B[k][j..j+3]: B_row = B + k*nj*8
    movq    8(%rsp), %rax         // rax = nj
    imulq   %rdx, %rax            // rax = k*nj
    leaq    (%r13, %rax, 8), %rax // rax = &B[k][0]
    vmovupd (%rax, %rcx, 8), %ymm3 // ymm3 = B[k][j..j+3]
    
    vfmadd231pd %ymm2, %ymm3, %ymm0  // acc += A[i][k] * B[k][j..j+3]
    
    incq    %rdx
    jmp     .Lk1_vec
.Lk1_vec_end:
    
    vmulpd  %ymm15, %ymm0, %ymm0   // * alpha
    vmovupd %ymm0, (%r11, %rcx, 8) // store tmp[i][j..j+3]
    
    addq    $4, %rcx
    jmp     .Lj1
    
.Lj1_scalar:
    // Handle remaining j's (1, 2, or 3)
    cmpq    8(%rsp), %rcx
    jge     .Lj1_end
    
    // Compute tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rdx, %rdx            // rdx = k
.Lk1_scal:
    cmpq    16(%rsp), %rdx
    jge     .Lk1_scal_end
    
    vmovsd  (%r10, %rdx, 8), %xmm1   // A[i][k]
    
    movq    8(%rsp), %rax           // rax = nj
    imulq   %rdx, %rax              // rax = k*nj
    addq    %rcx, %rax              // rax = k*nj + j
    vmovsd  (%r13, %rax, 8), %xmm2  // B[k][j]
    
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0
    
    incq    %rdx
    jmp     .Lk1_scal
.Lk1_scal_end:
    
    vmulsd  %xmm15, %xmm0, %xmm0     // * alpha
    vmovsd  %xmm0, (%r11, %rcx, 8)   // tmp[i][j]
    
    incq    %rcx
    jmp     .Lj1_scalar
    
.Lj1_end:
    incq    %r8
    jmp     .Li1
    
.Li1_end:

    // ============================================================
    // Loop 2: D[i*nl+j] = beta * D[i*nl+j] + sum_k tmp[i*nj+k] * C[k*nl+j]
    // ============================================================
    
    xorq    %r8, %r8              // r8 = i
.Li2:
    cmpq    (%rsp), %r8           // r8 < ni?
    jge     .Li2_end
    
    // Compute tmp_row = tmp + i*nj*8
    movq    8(%rsp), %rax         // rax = nj
    imulq   %r8, %rax             // rax = i*nj
    leaq    (%r15, %rax, 8), %r10 // r10 = &tmp[i][0]
    
    // Compute D_row = D + i*nl*8
    movq    24(%rsp), %rax        // rax = nl
    imulq   %r8, %rax             // rax = i*nl
    leaq    (%rbx, %rax, 8), %r11 // r11 = &D[i][0]
    
    xorq    %rcx, %rcx            // rcx = j (l)
.Ll2:
    cmpq    24(%rsp), %rcx        // rcx < nl?
    jge     .Ll2_end
    
    // Check remaining = nl - j
    movq    24(%rsp), %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      .Ll2_scalar
    
    // Vectorized: process 4 columns at a time
    vmovupd (%r11, %rcx, 8), %ymm0     // ymm0 = D[i][j..j+3]
    vmulpd  %ymm14, %ymm0, %ymm0       // ymm0 = beta * D[i][j..j+3]
    
    xorq    %rdx, %rdx            // rdx = k
.Lk2_vec:
    cmpq    8(%rsp), %rdx         // rdx < nj?
    jge     .Lk2_vec_end
    
    // Load tmp[i][k], broadcast to ymm
    vmovsd  (%r10, %rdx, 8), %xmm1
    vbroadcastsd %xmm1, %ymm2
    
    // Load C[k][j..j+3]: C_row = C + k*nl*8
    movq    24(%rsp), %rax        // rax = nl
    imulq   %rdx, %rax            // rax = k*nl
    leaq    (%r12, %rax, 8), %rax // rax = &C[k][0]
    vmovupd (%rax, %rcx, 8), %ymm3 // ymm3 = C[k][j..j+3]
    
    vfmadd231pd %ymm2, %ymm3, %ymm0  // acc += tmp[i][k] * C[k][j..j+3]
    
    incq    %rdx
    jmp     .Lk2_vec
.Lk2_vec_end:
    
    vmovupd %ymm0, (%r11, %rcx, 8)    // store D[i][j..j+3]
    
    addq    $4, %rcx
    jmp     .Ll2
    
.Ll2_scalar:
    // Handle remaining j's (1, 2, or 3)
    cmpq    24(%rsp), %rcx
    jge     .Ll2_end
    
    // D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
    vmovsd  (%r11, %rcx, 8), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0      // beta * D[i][j]
    
    xorq    %rdx, %rdx            // rdx = k
.Lk2_scal:
    cmpq    8(%rsp), %rdx         // rdx < nj?
    jge     .Lk2_scal_end
    
    vmovsd  (%r10, %rdx, 8), %xmm1   // tmp[i][k]
    
    movq    24(%rsp), %rax           // rax = nl
    imulq   %rdx, %rax               // rax = k*nl
    addq    %rcx, %rax               // rax = k*nl + j
    vmovsd  (%r12, %rax, 8), %xmm2   // C[k][j]
    
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0
    
    incq    %rdx
    jmp     .Lk2_scal
.Lk2_scal_end:
    
    vmovsd  %xmm0, (%r11, %rcx, 8)   // D[i][j]
    
    incq    %rcx
    jmp     .Ll2_scalar
    
.Ll2_end:
    incq    %r8
    jmp     .Li2
    
.Li2_end:

    vzeroupper
    
    // Epilogue
    addq    $32, %rsp             // free local storage
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    
    .size mm2, .-mm2
