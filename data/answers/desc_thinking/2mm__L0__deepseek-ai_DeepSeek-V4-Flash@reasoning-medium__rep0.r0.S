    .text
    .globl mm2
    .type mm2, @function
mm2:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    # Save arguments into callee-saved/stack
    movq    %rdi, %rbx       # ni
    movq    %rsi, %r12       # nj
    movq    %rdx, %r13       # nk
    movq    %rcx, %r14       # nl

    # store pointers
    movq    16(%rbp), %rax
    movq    %rax, -8(%rbp)   # tmp
    movq    24(%rbp), %rax
    movq    %rax, -16(%rbp)  # A
    movq    32(%rbp), %rax
    movq    %rax, -24(%rbp)  # B
    movq    40(%rbp), %rax
    movq    %rax, -32(%rbp)  # C
    movq    48(%rbp), %rax
    movq    %rax, -40(%rbp)  # D

    # store alpha, beta as doubles
    vmovsd  %xmm0, -48(%rbp)
    vmovsd  %xmm1, -56(%rbp)

    # ============ Part 1: tmp = alpha * A * B ============
    xorl    %eax, %eax            # i = 0
.L1_i_loop:
    cmpq    %rbx, %rax
    jge     .L1_done

    # A_base = A + i*nk
    movq    -16(%rbp), %r8
    movq    %r13, %rdx
    imulq   %rax, %rdx
    leaq    (%r8,%rdx,8), %r8     # r8 = A + i*nk*8

    # tmp_base = tmp + i*nj
    movq    -8(%rbp), %r15
    movq    %r12, %rcx
    imulq   %rax, %rcx
    leaq    (%r15,%rcx,8), %rdi   # rdi = tmp + i*nj*8

    # zero tmp row
    xorl    %ecx, %ecx            # j = 0
.L1_zero_loop:
    cmpq    %r12, %rcx
    jge     .L1_zero_done
    movq    $0, (%rdi,%rcx,8)
    incq    %rcx
    jmp     .L1_zero_loop
.L1_zero_done:

    # k loop
    xorl    %ecx, %ecx            # k = 0
.L1_k_loop:
    cmpq    %r13, %rcx
    jge     .L1_next_i

    # scalar = alpha * A[i*nk + k]
    vmovsd  (%r8,%rcx,8), %xmm0   # A element
    vmovsd  -48(%rbp), %xmm1      # alpha
    vmulsd  %xmm1, %xmm0, %xmm0   # alpha * A
    vbroadcastsd %xmm0, %ymm2     # ymm2 = broadcast scalar

    # B_row = B + k*nj
    movq    -24(%rbp), %r9
    movq    %r12, %rdx
    imulq   %rcx, %rdx
    leaq    (%r9,%rdx,8), %rsi    # rsi = B + k*nj*8

    # vector loop over j (chunks of 4)
    xorl    %eax, %eax            # j = 0
    movq    %r12, %rdx
    andq    $-4, %rdx             # rdx = nj & ~3 (vector limit)
    cmpq    %rdx, %rax
    jge     .L1_scalar_start

.L1_vec_j_loop:
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vmovupd (%rdi,%rax,8), %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rax,8)
    addq    $4, %rax
    cmpq    %rdx, %rax
    jl      .L1_vec_j_loop

.L1_scalar_start:
    cmpq    %r12, %rax
    jge     .L1_k_done
.L1_scalar_j_loop:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1   # scalar * B
    vmovsd  (%rdi,%rax,8), %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi,%rax,8)
    incq    %rax
    cmpq    %r12, %rax
    jl      .L1_scalar_j_loop

.L1_k_done:
    incq    %rcx
    jmp     .L1_k_loop

.L1_next_i:
    incq    %rax
    jmp     .L1_i_loop
.L1_done:

    # ============ Part 2: D = beta*D + tmp * C ============
    xorl    %eax, %eax            # i = 0
.L2_i_loop:
    cmpq    %rbx, %rax
    jge     .L2_done

    # D_base = D + i*nl
    movq    -40(%rbp), %r11
    movq    %r14, %rcx
    imulq   %rax, %rcx
    leaq    (%r11,%rcx,8), %rdi   # rdi = D + i*nl*8

    # tmp_base = tmp + i*nj
    movq    -8(%rbp), %r15
    movq    %r12, %rdx
    imulq   %rax, %rdx
    leaq    (%r15,%rdx,8), %rsi   # rsi = tmp + i*nj*8

    # Scale D row by beta
    vmovsd  -56(%rbp), %xmm0
    vbroadcastsd %xmm0, %ymm4     # ymm4 = beta broadcast

    # vector scaling
    xorl    %ecx, %ecx            # j = 0
    movq    %r14, %rdx
    andq    $-4, %rdx
    cmpq    %rdx, %rcx
    jge     .L2_scale_scalar_start

.L2_scale_vec_loop:
    vmovupd (%rdi,%rcx,8), %ymm1
    vmulpd  %ymm4, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rcx,8)
    addq    $4, %rcx
    cmpq    %rdx, %rcx
    jl      .L2_scale_vec_loop

.L2_scale_scalar_start:
    cmpq    %r14, %rcx
    jge     .L2_scale_done
.L2_scale_scalar_loop:
    vmovsd  (%rdi,%rcx,8), %xmm0
    vmovsd  -56(%rbp), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rcx,8)
    incq    %rcx
    cmpq    %r14, %rcx
    jl      .L2_scale_scalar_loop

.L2_scale_done:

    # k loop
    xorl    %ecx, %ecx            # k = 0
.L2_k_loop:
    cmpq    %r12, %rcx
    jge     .L2_next_i

    # scalar = tmp_base[k]
    vmovsd  (%rsi,%rcx,8), %xmm0
    vbroadcastsd %xmm0, %ymm2     # ymm2 = broadcast tmp_scalar

    # C_row = C + k*nl
    movq    -32(%rbp), %r10
    movq    %r14, %rdx
    imulq   %rcx, %rdx
    leaq    (%r10,%rdx,8), %r8    # r8 = C + k*nl*8

    # vector update of D row
    xorl    %eax, %eax            # j = 0
    movq    %r14, %rdx
    andq    $-4, %rdx
    cmpq    %rdx, %rax
    jge     .L2_scalar_start

.L2_vec_j_loop:
    vmovupd (%r8,%rax,8), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vmovupd (%rdi,%rax,8), %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rax,8)
    addq    $4, %rax
    cmpq    %rdx, %rax
    jl      .L2_vec_j_loop

.L2_scalar_start:
    cmpq    %r14, %rax
    jge     .L2_k_done
.L2_scalar_j_loop:
    vmovsd  (%r8,%rax,8), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1   # scalar * C
    vmovsd  (%rdi,%rax,8), %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi,%rax,8)
    incq    %rax
    cmpq    %r14, %rax
    jl      .L2_scalar_j_loop

.L2_k_done:
    incq    %rcx
    jmp     .L2_k_loop

.L2_next_i:
    incq    %rax
    jmp     .L2_i_loop
.L2_done:

    # Epilogue
    vzeroupper
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm2, .-mm2
