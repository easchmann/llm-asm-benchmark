    .text
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#  rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
#  rcx = C,  r8  = A,  r9 = B

gemm:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Early exit guards (sizes are >= 1 per spec, but be safe)
    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    # Broadcast alpha and beta
    vbroadcastsd %xmm0, %ymm14          # ymm14 = alpha (4x)
    vbroadcastsd %xmm1, %ymm15          # ymm15 = beta  (4x)

    mov     %rdi, %r10                  # r10 = ni (row counter)
    mov     %rcx, %r11                  # r11 = C row pointer
    mov     %r8,  %r12                  # r12 = A row pointer

    lea     0(,%rsi,8), %r13            # r13 = nj*8  = row stride bytes (C and B)

.Lrow_loop:
    # ---------------- Phase 1: C[i][*] *= beta ----------------
    xor     %rax, %rax                  # j = 0
    mov     %rsi, %rbx
    and     $-4, %rbx                   # rbx = nj & ~3  (vector limit)
    test    %rbx, %rbx
    jle     .Lbeta_tail

.Lbeta_vec:
    vmulpd  (%r11,%rax,8), %ymm15, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)
    add     $4, %rax
    cmp     %rbx, %rax
    jl      .Lbeta_vec

.Lbeta_tail:
    cmp     %rsi, %rax
    jge     .Lbeta_done
.Lbeta_tail_loop:
    vmulsd  (%r11,%rax,8), %xmm15, %xmm0
    vmovsd  %xmm0, (%r11,%rax,8)
    add     $1, %rax
    cmp     %rsi, %rax
    jl      .Lbeta_tail_loop
.Lbeta_done:

    # ---------------- Phase 2: accumulate over k ----------------
    test    %rdx, %rdx
    jle     .Lrow_next

    mov     %rdx, %r14                  # r14 = k counter
    mov     %r9,  %r15                  # r15 = B row pointer (B + k*nj)
    mov     %r12, %rcx                  # rcx = &A[i][k]

.Lk_loop:
    # s = alpha * A[i][k]
    vmovsd  (%rcx), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm13          # ymm13 = s (4x)

    xor     %rax, %rax                  # j = 0
    test    %rbx, %rbx
    jle     .Lj_tail

.Lj_vec:
    vmovupd (%r15,%rax,8), %ymm0        # B[k][j..j+3]
    vmulpd  %ymm13, %ymm0, %ymm0
    vaddpd  (%r11,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)
    add     $4, %rax
    cmp     %rbx, %rax
    jl      .Lj_vec

.Lj_tail:
    cmp     %rsi, %rax
    jge     .Lj_done
.Lj_tail_loop:
    vmovsd  (%r15,%rax,8), %xmm0
    vmulsd  %xmm13, %xmm0, %xmm0
    vaddsd  (%r11,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rax,8)
    add     $1, %rax
    cmp     %rsi, %rax
    jl      .Lj_tail_loop
.Lj_done:

    add     $8, %rcx                    # ++k in A row
    add     %r13, %r15                  # next B row
    sub     $1, %r14
    jg      .Lk_loop

.Lrow_next:
    add     %r13, %r11                  # next C row
    lea     0(,%rdx,8), %rax
    add     %rax, %r12                  # next A row (A + i*nk)
    sub     $1, %r10
    jg      .Lrow_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
