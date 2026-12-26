    .text
    .globl mm2
    .type mm2, @function

mm2:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load stack arguments (after 6 pushes, rsp offset 48 + 8 = 56)
    movq    56(%rsp), %rbx    # tmp
    movq    64(%rsp), %rbp    # A
    movq    72(%rsp), %r8     # B
    movq    80(%rsp), %r9     # C
    movq    88(%rsp), %r10    # D

    # Save dimensions in callee-saved registers
    movq    %rdi, %r12        # ni
    movq    %rsi, %r13        # nj
    movq    %rdx, %r14        # nk
    movq    %rcx, %r15        # nl

    # Preserve alpha and beta in non-volatile XMM registers
    movsd   %xmm0, %xmm10
    movsd   %xmm1, %xmm11

    # ------------------------------------------------------------------
    # First Phase: tmp = alpha * (A * B)
    # for i in 0..ni-1:
    #   tmp_row = tmp + i*nj
    #   zero tmp_row
    #   for k in 0..nk-1:
    #       a = A[i][k]
    #       B_row = B + k*nj
    #       for j: tmp_row[j] += a * B_row[j]
    #   for j: tmp_row[j] *= alpha
    # ------------------------------------------------------------------

    xorl    %edi, %edi        # i = 0
.L1_i:
    cmpq    %r12, %rdi
    jge     .L1_end_i

    # Compute tmp_row = tmp + i*nj
    movq    %rdi, %rax
    imulq   %r13, %rax
    leaq    (%rbx,%rax,8), %r11   # r11 = &tmp[i][0]

    # Zero tmp_row
    xorl    %esi, %esi          # j = 0
.L1_zero_j:
    cmpq    %r13, %rsi
    jge     .L1_zero_done
    movq    %r13, %rcx
    subq    %rsi, %rcx
    cmpq    $4, %rcx
    jl      .L1_zero_scalar
    vxorps  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rsi,8)
    addq    $4, %rsi
    jmp     .L1_zero_j
.L1_zero_scalar:
    movsd   $0.0, (%r11,%rsi,8)
    incq    %rsi
    jmp     .L1_zero_j
.L1_zero_done:

    # k loop
    xorl    %edx, %edx         # k = 0
.L1_k:
    cmpq    %r14, %rdx
    jge     .L1_end_k

    # a = A[i][k]
    movq    %rdi, %rax
    imulq   %r14, %rax
    leaq    (%rbp,%rax,8), %rcx  # &A[i][0]
    movsd   (%rcx,%rdx,8), %xmm3
    vbroadcastsd %xmm3, %ymm3   # ymm3 = replicated a

    # B_row = B + k*nj
    movq    %rdx, %rax
    imulq   %r13, %rax
    leaq    (%r8,%rax,8), %rax   # &B[k][0]

    # j loop
    xorl    %esi, %esi
.L1_j:
    cmpq    %r13, %rsi
    jge     .L1_end_j
    movq    %r13, %rcx
    subq    %rsi, %rcx
    cmpq    $4, %rcx
    jl      .L1_j_scalar
    # Vector: tmp_row[j:j+3] += a * B_row[j:j+3]
    vmovupd (%rax,%rsi,8), %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1
    vmovupd (%r11,%rsi,8), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%rsi,8)
    addq    $4, %rsi
    jmp     .L1_j
.L1_j_scalar:
    movsd   (%rax,%rsi,8), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   (%r11,%rsi,8), %xmm4
    movsd   %xmm4, (%r11,%rsi,8)
    incq    %rsi
    jmp     .L1_j
.L1_end_j:

    incq    %rdx
    jmp     .L1_k
.L1_end_k:

    # Multiply tmp_row by alpha
    vbroadcastsd %xmm10, %ymm4   # ymm4 = alpha
    xorl    %esi, %esi
.L1_alpha_j:
    cmpq    %r13, %rsi
    jge     .L1_alpha_done
    movq    %r13, %rcx
    subq    %rsi, %rcx
    cmpq    $4, %rcx
    jl      .L1_alpha_scalar
    vmovupd (%r11,%rsi,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r11,%rsi,8)
    addq    $4, %rsi
    jmp     .L1_alpha_j
.L1_alpha_scalar:
    movsd   (%r11,%rsi,8), %xmm5
    mulsd   %xmm10, %xmm5
    movsd   %xmm5, (%r11,%rsi,8)
    incq    %rsi
    jmp     .L1_alpha_j
.L1_alpha_done:

    incq    %rdi
    jmp     .L1_i
.L1_end_i:

    # ------------------------------------------------------------------
    # Second Phase: D = beta * D + tmp * C
    # for i in 0..ni-1:
    #   D_row = D + i*nl
    #   tmp_row = tmp + i*nj
    #   scale D_row by beta
    #   for k in 0..nj-1:
    #       a = tmp_row[k]
    #       C_row = C + k*nl
    #       for j: D_row[j] += a * C_row[j]
    # ------------------------------------------------------------------

    xorl    %edi, %edi         # i = 0
.L2_i:
    cmpq    %r12, %rdi
    jge     .L2_end_i

    # D_row = D + i*nl
    movq    %rdi, %rax
    imulq   %r15, %rax
    leaq    (%r10,%rax,8), %r11  # r11 = &D[i][0]

    # tmp_row = tmp + i*nj
    movq    %rdi, %rax
    imulq   %r13, %rax
    leaq    (%rbx,%rax,8), %r8   # r8 = &tmp[i][0]

    # Scale D_row by beta
    vbroadcastsd %xmm11, %ymm4   # ymm4 = beta
    xorl    %esi, %esi
.L2_scale_j:
    cmpq    %r15, %rsi
    jge     .L2_scale_done
    movq    %r15, %rcx
    subq    %rsi, %rcx
    cmpq    $4, %rcx
    jl      .L2_scale_scalar
    vmovupd (%r11,%rsi,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r11,%rsi,8)
    addq    $4, %rsi
    jmp     .L2_scale_j
.L2_scale_scalar:
    movsd   (%r11,%rsi,8), %xmm5
    mulsd   %xmm11, %xmm5
    movsd   %xmm5, (%r11,%rsi,8)
    incq    %rsi
    jmp     .L2_scale_j
.L2_scale_done:

    # k loop
    xorl    %edx, %edx         # k = 0
.L2_k:
    cmpq    %r13, %rdx
    jge     .L2_end_k

    # a = tmp_row[k]
    movsd   (%r8,%rdx,8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # C_row = C + k*nl
    movq    %rdx, %rax
    imulq   %r15, %rax
    leaq    (%r9,%rax,8), %rax   # &C[k][0]

    # j loop
    xorl    %esi, %esi
.L2_j:
    cmpq    %r15, %rsi
    jge     .L2_end_j
    movq    %r15, %rcx
    subq    %rsi, %rcx
    cmpq    $4, %rcx
    jl      .L2_j_scalar
    # Vector: D_row[j:j+3] += a * C_row[j:j+3]
    vmovupd (%rax,%rsi,8), %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1
    vmovupd (%r11,%rsi,8), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%rsi,8)
    addq    $4, %rsi
    jmp     .L2_j
.L2_j_scalar:
    movsd   (%rax,%rsi,8), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   (%r11,%rsi,8), %xmm4
    movsd   %xmm4, (%r11,%rsi,8)
    incq    %rsi
    jmp     .L2_j
.L2_end_j:

    incq    %rdx
    jmp     .L2_k
.L2_end_k:

    incq    %rdi
    jmp     .L2_i
.L2_end_i:

    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
