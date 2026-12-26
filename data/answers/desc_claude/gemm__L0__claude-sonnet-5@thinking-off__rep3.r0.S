# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# Arguments (SysV AMD64):
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   xmm0 = alpha
#   xmm1 = beta
#   rcx = C
#   r8  = A
#   r9  = B

.text
.globl gemm
.type gemm,@function
gemm:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save scalar args into callee-saved regs
    movq    %rdi, %r12      # ni
    movq    %rsi, %r13      # nj
    movq    %rdx, %r14      # nk
    movq    %rcx, %r15      # C
    movq    %r8,  %rbx      # A
    movq    %r9,  %rbp      # B

    # Broadcast alpha and beta into ymm registers
    vmovddup %xmm0, %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2   # ymm2 = alpha x4
    vmovddup %xmm1, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm3   # ymm3 = beta x4 (not used directly for scalar tail, xmm1 kept too)

    xorq    %r10, %r10      # i = 0
.i_loop:
    cmpq    %r12, %r10
    jge     .done

    # row_C = C + i*nj
    movq    %r10, %rax
    imulq   %r13, %rax
    leaq    (%r15,%rax,8), %r8      # r8 = C row pointer

    # ---- scale C row by beta ----
    movq    %r13, %rax             # nj
    movq    %r8, %rcx              # pointer

.beta_vec_loop:
    cmpq    $4, %rax
    jl      .beta_tail_setup
    vmovupd (%rcx), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx)
    addq    $32, %rcx
    subq    $4, %rax
    jmp     .beta_vec_loop

.beta_tail_setup:
    testq   %rax, %rax
    jz      .beta_done
.beta_tail_loop:
    vmovsd  (%rcx), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx)
    addq    $8, %rcx
    decq    %rax
    jnz     .beta_tail_loop
.beta_done:

    # row_A base = A + i*nk
    movq    %r10, %rax
    imulq   %r14, %rax
    leaq    (%rbx,%rax,8), %r11    # r11 = A row pointer base

    xorq    %rdx, %rdx             # k = 0
.k_loop:
    cmpq    %r14, %rdx
    jge     .k_done

    # a_val = A[i*nk + k]
    vmovsd  (%r11,%rdx,8), %xmm5
    vmovddup %xmm5, %xmm5
    vinsertf128 $1, %xmm5, %ymm5, %ymm5
    vmulpd  %ymm2, %ymm5, %ymm6      # ymm6 = alpha*a_val broadcast x4

    # row_B = B + k*nj
    movq    %rdx, %rax
    imulq   %r13, %rax
    leaq    (%rbp,%rax,8), %r9       # r9 = B row pointer

    movq    %r8, %rcx                # C row pointer (reset for this k)
    movq    %r13, %rax               # nj counter

.j_vec_loop:
    cmpq    $4, %rax
    jl      .j_tail_setup
    vmovupd (%rcx), %ymm7
    vmovupd (%r9), %ymm8
    vmulpd  %ymm6, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm7, %ymm7
    vmovupd %ymm7, (%rcx)
    addq    $32, %rcx
    addq    $32, %r9
    subq    $4, %rax
    jmp     .j_vec_loop

.j_tail_setup:
    testq   %rax, %rax
    jz      .j_done
.j_tail_loop:
    vmovsd  (%rcx), %xmm7
    vmovsd  (%r9), %xmm8
    vmulsd  %xmm6, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vmovsd  %xmm7, (%rcx)
    addq    $8, %rcx
    addq    $8, %r9
    decq    %rax
    jnz     .j_tail_loop
.j_done:

    incq    %rdx
    jmp     .k_loop

.k_done:
    incq    %r10
    jmp     .i_loop

.done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    vzeroupper
    ret
.size gemm, .-gemm
