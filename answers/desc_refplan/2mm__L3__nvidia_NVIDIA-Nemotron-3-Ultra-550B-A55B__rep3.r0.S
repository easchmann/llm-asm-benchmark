.file "mm2.S"
.text
.globl mm2
.type mm2, @function
mm2:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load stack arguments (B, C, D) into registers
    # Stack layout after 6 pushes (48 bytes): return address at 48(%rsp), B at 56, C at 64, D at 72
    movq    56(%rsp), %r10          # B base address
    movq    64(%rsp), %r11          # C base address (temporary, will hold A base)
    movq    72(%rsp), %r12          # D base address

    # Save A base address (passed in %r9) into %r11, overwriting C base (reloaded later)
    movq    %r9, %r11               # A base address

    # Broadcast beta to YMM3 for Phase 2 scaling
    vbroadcastsd %xmm1, %ymm3       # ymm3 = [beta, beta, beta, beta]

    # Prepare vector loop limit for Phase 1 (nj & -4)
    movq    %rsi, %r9               # nj
    andq    $-4, %r9                # r9 = nj_vec

    # Phase 1: tmp = alpha * A * B
    # tmp (%r8) is ni x nj, A (%r11) is ni x nk, B (%r10) is nk x nj
    xorq    %rbx, %rbx              # i = 0
.L_p1_outer:
    cmpq    %rdi, %rbx              # i < ni?
    jge     .L_p1_outer_end

    # r13 = tmp + i * nj * 8
    movq    %r8, %r13
    movq    %rbx, %rax
    imulq   %rsi, %rax              # i * nj
    leaq    (%r8,%rax,8), %r13

    # r14 = A + i * nk * 8
    movq    %r11, %r14              # A base
    movq    %rbx, %rax
    imulq   %rdx, %rax              # i * nk
    leaq    (%r11,%rax,8), %r14

    # Zero tmp row i (length nj)
    vxorpd  %ymm4, %ymm4, %ymm4
    xorq    %rax, %rax              # j = 0
.L_p1_zero_vec:
    cmpq    %r9, %rax               # j < nj_vec?
    jge     .L_p1_zero_scalar
    vmovupd %ymm4, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L_p1_zero_vec
.L_p1_zero_scalar:
    cmpq    %rsi, %rax              # j < nj?
    jge     .L_p1_zero_end
    movq    $0, (%r13,%rax,8)
    incq    %rax
    jmp     .L_p1_zero_scalar
.L_p1_zero_end:

    # Loop over k (0..nk-1)
    xorq    %rbp, %rbp              # k = 0
.L_p1_k_loop:
    cmpq    %rdx, %rbp              # k < nk?
    jge     .L_p1_k_end

    # s = alpha * A[i][k]; broadcast to ymm2
    vmovsd  (%r14,%rbp,8), %xmm2    # A[i][k]
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2       # ymm2 = s

    # r15 = B + k * nj * 8
    movq    %r10, %r15              # B base
    movq    %rbp, %rax
    imulq   %rsi, %rax              # k * nj
    leaq    (%r10,%rax,8), %r15

    # Loop over j (0..nj-1): tmp[i][j] += s * B[k][j]
    xorq    %rax, %rax              # j = 0
.L_p1_j_vec:
    cmpq    %r9, %rax               # j < nj_vec?
    jge     .L_p1_j_scalar
    vmovupd (%r15,%rax,8), %ymm4    # B[k][j:j+4]
    vmulpd  %ymm2, %ymm4, %ymm4     # s * B[k][j:j+4]
    vaddpd  (%r13,%rax,8), %ymm4, %ymm4 # + tmp[i][j:j+4]
    vmovupd %ymm4, (%r13,%rax,8)    # store
    addq    $4, %rax
    jmp     .L_p1_j_vec
.L_p1_j_scalar:
    cmpq    %rsi, %rax              # j < nj?
    jge     .L_p1_j_end
    vmovsd  (%r15,%rax,8), %xmm4    # B[k][j]
    vmulsd  %xmm2, %xmm4, %xmm4     # s * B[k][j]
    vaddsd  (%r13,%rax,8), %xmm4, %xmm4 # + tmp[i][j]
    vmovsd  %xmm4, (%r13,%rax,8)    # store
    incq    %rax
    jmp     .L_p1_j_scalar
.L_p1_j_end:

    incq    %rbp
    jmp     .L_p1_k_loop
.L_p1_k_end:

    incq    %rbx
    jmp     .L_p1_outer
.L_p1_outer_end:

    # Phase 2: D = beta * D + tmp * C
    # Reload C base address (overwritten by A base in %r11)
    movq    64(%rsp), %r11          # C base address
    # Prepare vector loop limit for Phase 2 (nl & -4)
    movq    %rcx, %r9               # nl
    andq    $-4, %r9                # r9 = nl_vec

    xorq    %rbx, %rbx              # i = 0
.L_p2_outer:
    cmpq    %rdi, %rbx              # i < ni?
    jge     .L_p2_outer_end

    # r13 = tmp + i * nj * 8
    movq    %r8, %r13
    movq    %rbx, %rax
    imulq   %rsi, %rax              # i * nj
    leaq    (%r8,%rax,8), %r13

    # r14 = D + i * nl * 8
    movq    %r12, %r14              # D base
    movq    %rbx, %rax
    imulq   %rcx, %rax              # i * nl
    leaq    (%r12,%rax,8), %r14

    # Scale D row i by beta: D[i][l] *= beta
    xorq    %rax, %rax              # l = 0
.L_p2_scale_vec:
    cmpq    %r9, %rax               # l < nl_vec?
    jge     .L_p2_scale_scalar
    vmovupd (%r14,%rax,8), %ymm4    # D[i][l:l+4]
    vmulpd  %ymm3, %ymm4, %ymm4     # beta * D[i][l:l+4]
    vmovupd %ymm4, (%r14,%rax,8)    # store
    addq    $4, %rax
    jmp     .L_p2_scale_vec
.L_p2_scale_scalar:
    cmpq    %rcx, %rax              # l < nl?
    jge     .L_p2_scale_end
    vmovsd  (%r14,%rax,8), %xmm4    # D[i][l]
    vmulsd  %xmm1, %xmm4, %xmm4     # beta * D[i][l]
    vmovsd  %xmm4, (%r14,%rax,8)    # store
    incq    %rax
    jmp     .L_p2_scale_scalar
.L_p2_scale_end:

    # Loop over j (0..nj-1): D[i] += tmp[i][j] * C[j]
    xorq    %rbp, %rbp              # j = 0
.L_p2_j_loop:
    cmpq    %rsi, %rbp              # j < nj?
    jge     .L_p2_j_end

    # Broadcast tmp[i][j] to ymm2
    vmovsd  (%r13,%rbp,8), %xmm2    # tmp[i][j]
    vbroadcastsd %xmm2, %ymm2       # ymm2 = tmp[i][j]

    # r15 = C + j * nl * 8
    movq    %r11, %r15              # C base
    movq    %rbp, %rax
    imulq   %rcx, %rax              # j * nl
    leaq    (%r11,%rax,8), %r15

    # Loop over l (0..nl-1): D[i][l] += tmp[i][j] * C[j][l]
    xorq    %rax, %rax              # l = 0
.L_p2_l_vec:
    cmpq    %r9, %rax               # l < nl_vec?
    jge     .L_p2_l_scalar
    vmovupd (%r15,%rax,8), %ymm4    # C[j][l:l+4]
    vmulpd  %ymm2, %ymm4, %ymm4     # tmp[i][j] * C[j][l:l+4]
    vaddpd  (%r14,%rax,8), %ymm4, %ymm4 # + D[i][l:l+4]
    vmovupd %ymm4, (%r14,%rax,8)    # store
    addq    $4, %rax
    jmp     .L_p2_l_vec
.L_p2_l_scalar:
    cmpq    %rcx, %rax              # l < nl?
    jge     .L_p2_l_end
    vmovsd  (%r15,%rax,8), %xmm4    # C[j][l]
    vmulsd  %xmm2, %xmm4, %xmm4     # tmp[i][j] * C[j][l]
    vaddsd  (%r14,%rax,8), %xmm4, %xmm4 # + D[i][l]
    vmovsd  %xmm4, (%r14,%rax,8)    # store
    incq    %rax
    jmp     .L_p2_l_scalar
.L_p2_l_end:

    incq    %rbp
    jmp     .L_p2_j_loop
.L_p2_j_end:

    incq    %rbx
    jmp     .L_p2_outer
.L_p2_outer_end:

    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm2, .-mm2
