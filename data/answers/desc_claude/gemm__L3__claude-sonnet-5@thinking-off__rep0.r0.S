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
#
# C[i,j] = beta*C[i,j] + alpha * sum_k A[i,k]*B[k,j]

    .text
    .globl gemm
    .type gemm, @function
gemm:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save scalar params
    movq    %rdi, %r10        # ni
    movq    %rsi, %r11        # nj
    movq    %rdx, %r12        # nk
    movq    %rcx, %r13        # C
    movq    %r8,  %r14        # A
    movq    %r9,  %r15        # B

    # Broadcast alpha, beta into ymm registers
    vmovddup %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm2   # ymm2 = alpha x4
    vmovddup %xmm1, %xmm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm3   # ymm3 = beta x4

    testq   %r10, %r10
    jle     .Ldone
    testq   %r11, %r11
    jle     .Ldone
    testq   %r12, %r12
    jle     .Ldone

    # nj * 8 (row stride of C in bytes)
    leaq    (%r11,%r11,0), %rax   # unused placeholder (not needed)

    xorq    %rbx, %rbx            # rbx = i (row index)

.Lrow_loop:
    # pointer to C row: C + i*nj
    movq    %rbx, %rax
    imulq   %r11, %rax
    leaq    (%r13,%rax,8), %r8     # r8 = Crow pointer (reuse r8, A base saved separately)
    # Need A base too; save original A pointer before overwrite - use rbp slot? use r9 for Arow
    movq    %r14, %rax
    movq    %rbx, %rdx
    imulq   %r12, %rdx             # i*nk
    leaq    (%r14,%rdx,8), %r9      # r9 = Arow pointer (A + i*nk)

    xorq    %rcx, %rcx             # rcx = j (column index)

.Lcol_loop:
    # process 4 columns at a time if possible
    movq    %r11, %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      .Lcol_scalar_setup

    # Compute sum_k A[i,k] * B[k,j..j+3] into ymm4
    vxorpd  %ymm4, %ymm4, %ymm4
    xorq    %rdx, %rdx            # k = 0

.Lk_loop_vec:
    cmpq    %r12, %rdx
    jge     .Lk_loop_vec_done
    # A[i,k] scalar broadcast
    vmovsd  (%r9,%rdx,8), %xmm5
    vmovddup %xmm5, %xmm5
    vinsertf128 $1, %xmm5, %ymm5, %ymm5
    # B row k, cols j..j+3 : B + k*nj + j
    movq    %rdx, %rax
    imulq   %r11, %rax
    addq    %rcx, %rax
    leaq    (%r15,%rax,8), %rax
    vmovupd (%rax), %ymm6
    vmulpd  %ymm5, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    incq    %rdx
    jmp     .Lk_loop_vec

.Lk_loop_vec_done:
    # ymm4 = sum. Now result = alpha*ymm4 + beta*C[i,j..j+3]
    vmulpd  %ymm2, %ymm4, %ymm4
    vmovupd (%r8,%rcx,8), %ymm7
    vmulpd  %ymm3, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm4, %ymm4
    vmovupd %ymm4, (%r8,%rcx,8)

    addq    $4, %rcx
    jmp     .Lcol_loop

.Lcol_scalar_setup:
    cmpq    %r11, %rcx
    jge     .Lcol_done

.Lcol_scalar:
    cmpq    %r11, %rcx
    jge     .Lcol_done

    xorpd   %xmm4, %xmm4
    xorq    %rdx, %rdx           # k = 0

.Lk_loop_scalar:
    cmpq    %r12, %rdx
    jge     .Lk_loop_scalar_done
    movsd   (%r9,%rdx,8), %xmm5
    movq    %rdx, %rax
    imulq   %r11, %rax
    addq    %rcx, %rax
    movsd   (%r15,%rax,8), %xmm6
    mulsd   %xmm5, %xmm6
    addsd   %xmm6, %xmm4
    incq    %rdx
    jmp     .Lk_loop_scalar

.Lk_loop_scalar_done:
    mulsd   %xmm0, %xmm4         # alpha * sum  (xmm0 holds alpha scalar, lower lane)
    movsd   (%r8,%rcx,8), %xmm6
    mulsd   %xmm1, %xmm6         # beta * C
    addsd   %xmm6, %xmm4
    movsd   %xmm4, (%r8,%rcx,8)

    incq    %rcx
    jmp     .Lcol_scalar

.Lcol_done:
    incq    %rbx
    cmpq    %r10, %rbx
    jl      .Lrow_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size gemm, .-gemm
