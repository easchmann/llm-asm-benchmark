# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# Arguments (System V AMD64):
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   xmm0 = alpha
#   xmm1 = beta
#   rcx = C
#   r8  = A
#   r9  = B

.globl gemm
.text
.type gemm,@function
gemm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save args into stable registers
    movq    %rdi, %r10      # ni
    movq    %rsi, %r11      # nj
    movq    %rdx, %r12      # nk
    movq    %rcx, %r13      # C
    movq    %r8,  %r14      # A
    movq    %r9,  %r15      # B

    test    %r10, %r10
    jle     .Ldone
    test    %r11, %r11
    jle     .Ldone
    test    %r12, %r12
    jle     .Ldone

    # Broadcast alpha and beta into ymm registers
    vmovddup %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm2   # ymm2 = alpha broadcast (4x)
    vmovddup %xmm1, %xmm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm3   # ymm3 = beta broadcast (4x)

    xorq    %rbp, %rbp       # i = 0

.Li_loop:
    cmpq    %r10, %rbp
    jge     .Ldone

    # rowC = C + i*nj
    movq    %rbp, %rax
    imulq   %r11, %rax
    leaq    (%r13,%rax,8), %rbx    # rbx = rowC pointer

    # rowA = A + i*nk
    movq    %rbp, %rax
    imulq   %r12, %rax
    leaq    (%r14,%rax,8), %r9     # r9 = rowA pointer (A row base), reuse r9 since B ptr saved in r15

    # --- Scale row of C by beta: for j in 0..nj: C[j] *= beta ---
    xorq    %rcx, %rcx             # j = 0
.Lscale_loop:
    movq    %r11, %rax
    subq    %rcx, %rax             # remaining = nj - j
    cmpq    $4, %rax
    jl      .Lscale_tail

    vmovupd (%rbx,%rcx,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rbx,%rcx,8)
    addq    $4, %rcx
    jmp     .Lscale_loop

.Lscale_tail:
    cmpq    %r11, %rcx
    jge     .Lscale_done
    vmovsd  (%rbx,%rcx,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%rbx,%rcx,8)
    incq    %rcx
    jmp     .Lscale_tail
.Lscale_done:

    # --- Main k loop ---
    xorq    %rdx, %rdx             # k = 0
.Lk_loop:
    cmpq    %r12, %rdx
    jge     .Lk_done

    # a_val = rowA[k]
    vmovsd  (%r9,%rdx,8), %xmm5
    # broadcast alpha*a_val into ymm6
    vmulsd  %xmm2, %xmm5, %xmm5     # xmm5 = alpha * a_val (scalar, since xmm2 low lane = alpha)
    vmovddup %xmm5, %xmm5
    vinsertf128 $1, %xmm5, %ymm5, %ymm6   # ymm6 = broadcast(alpha*a_val)

    # rowB = B + k*nj
    movq    %rdx, %rax
    imulq   %r11, %rax
    leaq    (%r15,%rax,8), %r8      # r8 = rowB pointer, reuse r8 since A base saved in r14

    xorq    %rcx, %rcx              # j = 0
.Lj_loop:
    movq    %r11, %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      .Lj_tail

    vmovupd (%rbx,%rcx,8), %ymm4
    vmovupd (%r8,%rcx,8), %ymm7
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm4, %ymm4
    vmovupd %ymm4, (%rbx,%rcx,8)
    addq    $4, %rcx
    jmp     .Lj_loop

.Lj_tail:
    cmpq    %r11, %rcx
    jge     .Lj_done
    vmovsd  (%rbx,%rcx,8), %xmm4
    vmovsd  (%r8,%rcx,8), %xmm7
    vmulsd  %xmm6, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm4, %xmm4
    vmovsd  %xmm4, (%rbx,%rcx,8)
    incq    %rcx
    jmp     .Lj_tail
.Lj_done:

    incq    %rdx
    jmp     .Lk_loop
.Lk_done:

    incq    %rbp
    jmp     .Li_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size gemm,.-gemm
