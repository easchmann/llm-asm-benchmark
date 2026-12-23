    .text
    .globl  trmm
    .type   trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
# Computes B = alpha * A^T * B in place, A unit lower triangular.
# Row i done in increasing order: B(i,:) += A(k,i)*B(k,:) for k=i+1..m-1,
# then B(i,:) *= alpha.

trmm:
    push    %r12
    push    %r13

    # ymm7 = alpha in all four lanes
    vunpcklpd   %xmm0, %xmm0, %xmm7
    vinsertf128 $1, %xmm7, %ymm7, %ymm7

    # thresholds for the vectorized column loops
    mov     %rsi, %r12              # r12 = n - 16 (4x unrolled loop bound)
    sub     $16, %r12
    mov     %rsi, %r13              # r13 = n - 4  (single ymm loop bound)
    sub     $4, %r13

    xor     %r8d, %r8d              # r8 = i = 0
.Li_loop:
    cmp     %rdi, %r8
    jae     .Ldone

    # r10 = &B[i*n]  (row i of B, accumulated in place)
    mov     %rsi, %rax
    imul    %r8, %rax
    lea     (%rcx,%rax,8), %r10

    lea     1(%r8), %r9             # r9 = k = i + 1
.Lk_loop:
    cmp     %rdi, %r9
    jae     .Lscale_row

    # r11 = &B[k*n]  (source row k)
    mov     %rsi, %rax
    imul    %r9, %rax
    lea     (%rcx,%rax,8), %r11

    # ymm6 = broadcast A[k*m + i]  (strictly below diagonal, k > i)
    mov     %rdi, %rax
    imul    %r9, %rax
    add     %r8, %rax
    vbroadcastsd (%rdx,%rax,8), %ymm6

    xor     %eax, %eax              # rax = j = 0

    #--- 16 columns per iteration ---#
.Lk_j16:
    cmp     %r12, %rax
    jg      .Lk_j4
    vmovupd (%r10,%rax,8), %ymm0
    vmulpd  (%r11,%rax,8), %ymm6, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rax,8)
    vmovupd 32(%r10,%rax,8), %ymm0
    vmulpd  32(%r11,%rax,8), %ymm6, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, 32(%r10,%rax,8)
    vmovupd 64(%r10,%rax,8), %ymm0
    vmulpd  64(%r11,%rax,8), %ymm6, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, 64(%r10,%rax,8)
    vmovupd 96(%r10,%rax,8), %ymm0
    vmulpd  96(%r11,%rax,8), %ymm6, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, 96(%r10,%rax,8)
    add     $16, %rax
    jmp     .Lk_j16

    #--- 4 columns per iteration ---#
.Lk_j4:
    cmp     %r13, %rax
    jg      .Lk_j1
    vmovupd (%r10,%rax,8), %ymm0
    vmulpd  (%r11,%rax,8), %ymm6, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rax,8)
    add     $4, %rax
    jmp     .Lk_j4

    #--- scalar tail ---#
.Lk_j1:
    cmp     %rsi, %rax
    jae     .Lk_next
    vmovsd  (%r10,%rax,8), %xmm0
    vmulsd  (%r11,%rax,8), %xmm6, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%rax,8)
    inc     %rax
    jmp     .Lk_j1

.Lk_next:
    inc     %r9
    jmp     .Lk_loop

    #=== multiply completed row i by alpha ===#
.Lscale_row:
    xor     %eax, %eax              # j = 0

.Ls_j16:
    cmp     %r12, %rax
    jg      .Ls_j4
    vmulpd  (%r10,%rax,8), %ymm7, %ymm0
    vmovupd %ymm0, (%r10,%rax,8)
    vmulpd  32(%r10,%rax,8), %ymm7, %ymm0
    vmovupd %ymm0, 32(%r10,%rax,8)
    vmulpd  64(%r10,%rax,8), %ymm7, %ymm0
    vmovupd %ymm0, 64(%r10,%rax,8)
    vmulpd  96(%r10,%rax,8), %ymm7, %ymm0
    vmovupd %ymm0, 96(%r10,%rax,8)
    add     $16, %rax
    jmp     .Ls_j16

.Ls_j4:
    cmp     %r13, %rax
    jg      .Ls_j1
    vmulpd  (%r10,%rax,8), %ymm7, %ymm0
    vmovupd %ymm0, (%r10,%rax,8)
    add     $4, %rax
    jmp     .Ls_j4

.Ls_j1:
    cmp     %rsi, %rax
    jae     .Li_next
    vmulsd  (%r10,%rax,8), %xmm7, %xmm0
    vmovsd  %xmm0, (%r10,%rax,8)
    inc     %rax
    jmp     .Ls_j1

.Li_next:
    inc     %r8
    jmp     .Li_loop

.Ldone:
    vzeroupper
    pop     %r13
    pop     %r12
    ret
    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
