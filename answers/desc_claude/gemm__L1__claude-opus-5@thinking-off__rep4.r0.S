    .text
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B

gemm:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Sanity: ni, nj, nk >= 1 guaranteed.

    # Broadcast alpha and beta
    vbroadcastsd %xmm0, %ymm14        # alpha
    vbroadcastsd %xmm1, %ymm15        # beta

    mov     %rdi, %r10                # ni
    mov     %rsi, %r11                # nj
    # rdx = nk

    lea     0(,%r11,8), %rbx          # nj*8 = row stride bytes (C and B)
    lea     0(,%rdx,8), %r12          # nk*8 = row stride bytes (A)

    mov     %rcx, %r13                # C row pointer
    mov     %r8,  %r14                # A row pointer

    xor     %r15, %r15                # i = 0

.Li_loop:
    #---------------- Stage 1: C[i][*] *= beta ----------------
    xor     %rax, %rax                # j = 0
    mov     %r11, %rcx
    and     $-16, %rcx                # nj rounded down to 16
    je      .Lbeta_tail8_check

.Lbeta_16:
    vmulpd  0(%r13,%rax,8), %ymm15, %ymm0
    vmulpd  32(%r13,%rax,8), %ymm15, %ymm1
    vmulpd  64(%r13,%rax,8), %ymm15, %ymm2
    vmulpd  96(%r13,%rax,8), %ymm15, %ymm3
    vmovupd %ymm0, 0(%r13,%rax,8)
    vmovupd %ymm1, 32(%r13,%rax,8)
    vmovupd %ymm2, 64(%r13,%rax,8)
    vmovupd %ymm3, 96(%r13,%rax,8)
    add     $16, %rax
    cmp     %rcx, %rax
    jb      .Lbeta_16

.Lbeta_tail8_check:
    mov     %r11, %rcx
    and     $-4, %rcx
    cmp     %rcx, %rax
    jae     .Lbeta_scalar_check

.Lbeta_4:
    vmulpd  0(%r13,%rax,8), %ymm15, %ymm0
    vmovupd %ymm0, 0(%r13,%rax,8)
    add     $4, %rax
    cmp     %rcx, %rax
    jb      .Lbeta_4

.Lbeta_scalar_check:
    cmp     %r11, %rax
    jae     .Lbeta_done

.Lbeta_1:
    vmulsd  0(%r13,%rax,8), %xmm15, %xmm0
    vmovsd  %xmm0, 0(%r13,%rax,8)
    add     $1, %rax
    cmp     %r11, %rax
    jb      .Lbeta_1

.Lbeta_done:

    #---------------- Stage 2: accumulate over k ----------------
    # rsi: B row pointer (starts at B)
    mov     %r9, %rsi
    xor     %r8, %r8                  # k = 0

.Lk_loop:
    # scalar = alpha * A[i][k]
    vmulsd  0(%r14,%r8,8), %xmm14, %xmm13
    vbroadcastsd %xmm13, %ymm13

    xor     %rax, %rax                # j = 0
    mov     %r11, %rcx
    and     $-16, %rcx
    je      .Lj_tail4_check

.Lj_16:
    vmovupd 0(%r13,%rax,8), %ymm0
    vmovupd 32(%r13,%rax,8), %ymm1
    vmovupd 64(%r13,%rax,8), %ymm2
    vmovupd 96(%r13,%rax,8), %ymm3
    vmovupd 0(%rsi,%rax,8), %ymm4
    vmovupd 32(%rsi,%rax,8), %ymm5
    vmovupd 64(%rsi,%rax,8), %ymm6
    vmovupd 96(%rsi,%rax,8), %ymm7
    vmulpd  %ymm13, %ymm4, %ymm4
    vmulpd  %ymm13, %ymm5, %ymm5
    vmulpd  %ymm13, %ymm6, %ymm6
    vmulpd  %ymm13, %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    vmovupd %ymm0, 0(%r13,%rax,8)
    vmovupd %ymm1, 32(%r13,%rax,8)
    vmovupd %ymm2, 64(%r13,%rax,8)
    vmovupd %ymm3, 96(%r13,%rax,8)
    add     $16, %rax
    cmp     %rcx, %rax
    jb      .Lj_16

.Lj_tail4_check:
    mov     %r11, %rcx
    and     $-4, %rcx
    cmp     %rcx, %rax
    jae     .Lj_scalar_check

.Lj_4:
    vmovupd 0(%rsi,%rax,8), %ymm4
    vmulpd  %ymm13, %ymm4, %ymm4
    vaddpd  0(%r13,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, 0(%r13,%rax,8)
    add     $4, %rax
    cmp     %rcx, %rax
    jb      .Lj_4

.Lj_scalar_check:
    cmp     %r11, %rax
    jae     .Lj_done

.Lj_1:
    vmovsd  0(%rsi,%rax,8), %xmm4
    vmulsd  %xmm13, %xmm4, %xmm4
    vaddsd  0(%r13,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, 0(%r13,%rax,8)
    add     $1, %rax
    cmp     %r11, %rax
    jb      .Lj_1

.Lj_done:
    add     %rbx, %rsi                # B += nj (next k row)
    add     $1, %r8
    cmp     %rdx, %r8
    jb      .Lk_loop

    #---------------- next i ----------------
    add     %rbx, %r13                # C row += nj
    add     %r12, %r14                # A row += nk
    add     $1, %r15
    cmp     %r10, %r15
    jb      .Li_loop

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
