    .text
    .globl  gemm
    .type   gemm, @function
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B
gemm:
    push    %rbx
    push    %r12

    # broadcast alpha and beta into ymm4 / ymm5 (xmm0/xmm1 stay scalar copies)
    vbroadcastsd    %xmm0, %ymm4
    vbroadcastsd    %xmm1, %ymm5

    # r12 = B + nk*nj*8  (end pointer for B)
    mov     %rsi, %rax
    imul    %rdx, %rax
    lea     (%r9,%rax,8), %r12

    # rbx = nj*8  (row stride in bytes)
    lea     (,%rsi,8), %rbx

    # rdx = nj rounded down to a multiple of 4 (vector loop limit)
    mov     %rsi, %rdx
    and     $-4, %rdx

    xor     %r10d, %r10d            # i = 0
.Li:
    # ---- scale C[i][:] by beta ----
    xor     %eax, %eax              # j = 0
.Lbeta_v:
    cmp     %rdx, %rax
    jge     .Lbeta_s
    vmovupd (%rcx,%rax,8), %ymm6
    vmulpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%rcx,%rax,8)
    add     $4, %rax
    jmp     .Lbeta_v
.Lbeta_s:
    cmp     %rsi, %rax
    jge     .Lk_init
    vmovsd  (%rcx,%rax,8), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vmovsd  %xmm6, (%rcx,%rax,8)
    add     $1, %rax
    jmp     .Lbeta_s

    # ---- for k = 0..nk-1: C[i][:] += alpha*A[i][k] * B[k][:] ----
.Lk_init:
    mov     %r9, %r11               # r11 = &B[k][0], starts at B
.Lk:
    cmp     %r12, %r11
    jae     .Lk_done

    vbroadcastsd    (%r8), %ymm2
    vmulpd  %ymm4, %ymm2, %ymm2     # ymm2 = alpha*A[i][k] (x4)
    vmovsd  (%r8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3     # xmm3 = alpha*A[i][k] (scalar)
    add     $8, %r8                 # advance along A row

    xor     %eax, %eax              # j = 0
.Lj_v:
    cmp     %rdx, %rax
    jge     .Lj_s
    vmovupd (%r11,%rax,8), %ymm6
    vmulpd  %ymm2, %ymm6, %ymm6
    vaddpd  (%rcx,%rax,8), %ymm6, %ymm6
    vmovupd %ymm6, (%rcx,%rax,8)
    add     $4, %rax
    jmp     .Lj_v
.Lj_s:
    cmp     %rsi, %rax
    jge     .Lj_done
    vmovsd  (%r11,%rax,8), %xmm6
    vmulsd  %xmm3, %xmm6, %xmm6
    vaddsd  (%rcx,%rax,8), %xmm6, %xmm6
    vmovsd  %xmm6, (%rcx,%rax,8)
    add     $1, %rax
    jmp     .Lj_s
.Lj_done:
    add     %rbx, %r11              # next B row
    jmp     .Lk
.Lk_done:
    add     %rbx, %rcx              # next C row
    add     $1, %r10
    cmp     %rdi, %r10
    jl      .Li

    vzeroupper
    pop     %r12
    pop     %rbx
    ret
    .size   gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
