# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# C is ni x nj, A is ni x nk, B is nk x nj, all row-major.
# C = alpha * (A*B) + beta * C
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
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp          # align stack (6 pushes + this = even 16-byte align)

    movq    %rdi, %r10        # ni
    movq    %rsi, %r11        # nj
    movq    %rdx, %r12        # nk
    movq    %rcx, %r13        # C
    movq    %r8,  %r14        # A
    movq    %r9,  %r15        # B

    # Broadcast alpha, beta into ymm2/ymm3 (4 doubles each)
    vmovddup %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm2   # ymm2 = alpha x4
    vmovddup %xmm1, %xmm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm3   # ymm3 = beta x4

    testq   %r10, %r10
    jle     .Lfn_done
    testq   %r11, %r11
    jle     .Lfn_done

    xorq    %rbx, %rbx        # i = 0

.Lrow_loop:
    cmpq    %r10, %rbx
    jge     .Lfn_done

    # rowA = &A[i*nk]
    movq    %rbx, %rax
    imulq   %r12, %rax
    leaq    (%r14,%rax,8), %rbp

    # rowC = &C[i*nj]
    movq    %rbx, %rax
    imulq   %r11, %rax
    leaq    (%r13,%rax,8), %rsi    # rsi = rowC pointer (free to reuse, nj kept in r11)

    xorq    %rcx, %rcx        # j = 0

    # ---- vector loop: process 4 columns at a time ----
.Lcol_loop4:
    movq    %r11, %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      .Lcol_tail

    vxorpd  %ymm4, %ymm4, %ymm4   # acc = 0 (4 doubles)

    testq   %r12, %r12
    jle     .Lk_loop4_done

    xorq    %rdx, %rdx        # k = 0
.Lk_loop4:
    cmpq    %r12, %rdx
    jge     .Lk_loop4_done

    vbroadcastsd (%rbp,%rdx,8), %ymm5   # a = A[i,k] broadcast

    movq    %rdx, %rax
    imulq   %r11, %rax
    addq    %rcx, %rax
    leaq    (%r15,%rax,8), %r9          # &B[k*nj + j]

    vmovupd (%r9), %ymm6                # B[k, j..j+3]
    vfmadd231pd %ymm5, %ymm6, %ymm4     # acc += a * b   (ymm4 += ymm5*ymm6)

    incq    %rdx
    jmp     .Lk_loop4

.Lk_loop4_done:
    # acc now holds sum_k A[i,k]*B[k,j..j+3]
    vmulpd  %ymm2, %ymm4, %ymm4         # acc *= alpha

    vmovupd (%rsi,%rcx,8), %ymm7        # C[i, j..j+3]
    vmulpd  %ymm3, %ymm7, %ymm7         # C_old * beta
    vaddpd  %ymm7, %ymm4, %ymm4         # result = alpha*AB + beta*C
    vmovupd %ymm4, (%rsi,%rcx,8)        # store

    addq    $4, %rcx
    jmp     .Lcol_loop4

    # ---- scalar tail loop: remaining columns (< 4) ----
.Lcol_tail:
    cmpq    %r11, %rcx
    jge     .Lrow_next

    vxorpd  %xmm4, %xmm4, %xmm4         # acc = 0 (scalar double)

    xorq    %rdx, %rdx
.Lk_tail:
    cmpq    %r12, %rdx
    jge     .Lk_tail_done

    vmovsd  (%rbp,%rdx,8), %xmm5        # A[i,k]

    movq    %rdx, %rax
    imulq   %r11, %rax
    addq    %rcx, %rax
    vmovsd  (%r15,%rax,8), %xmm6        # B[k,j]

    vfmadd231sd %xmm5, %xmm6, %xmm4     # acc += a*b

    incq    %rdx
    jmp     .Lk_tail

.Lk_tail_done:
    vmulsd  %xmm2, %xmm4, %xmm4         # acc *= alpha (low lane of ymm2 has alpha)

    vmovsd  (%rsi,%rcx,8), %xmm7
    vmulsd  %xmm3, %xmm7, %xmm7         # C_old * beta
    vaddsd  %xmm7, %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi,%rcx,8)

    incq    %rcx
    jmp     .Lcol_tail

.Lrow_next:
    incq    %rbx
    jmp     .Lrow_loop

.Lfn_done:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size gemm, .-gemm
