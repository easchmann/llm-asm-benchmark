# =============================================================================
#  gemm  --  double precision, row-major:
#      C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k] * B[k][j]
#  System V AMD64 ABI:
#      gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#      rdi=ni  rsi=nj  rdx=nk  xmm0=alpha  xmm1=beta  rcx=C  r8=A  r9=B
#  Strategy: for each row of C, process the row in strips of 32 columns using
#  8 YMM accumulators that start with beta*C and accumulate alpha*A[i][k]*B
#  over k (order of operations matches the C reference exactly).
#  Column leftovers (< 32) use a generic vector loop plus a scalar loop.
#  Only AVX instructions (no AVX-512, no FMA). No calls.
# =============================================================================
    .text
    .globl gemm
    .type gemm, @function
    .p2align 4
gemm:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r15
    sub  $16, %rsp

    mov  %r8,  %r12               # r12 = A base
    mov  %r9,  %r13               # r13 = B base
    mov  %rcx, %rbp               # rbp = current C row base

    vmovsd %xmm0, (%rsp)
    vbroadcastsd (%rsp), %ymm2    # ymm2 = alpha broadcast
    vmovsd %xmm1, 8(%rsp)
    vbroadcastsd 8(%rsp), %ymm3   # ymm3 = beta broadcast

.Lrow_loop:                       # rdi = number of rows still to do
    xor  %r15, %r15               # r15 = first column (cs) of the strip

.Lstrip_head:
    mov  %rsi, %rax
    sub  %r15, %rax               # columns remaining in this row
    cmp  $32, %rax
    jl   .Lsmall

    # ---------------- 32-column strip (8 YMM accumulators) ----------------
    lea  (%r13,%r15,8), %rbx      # rbx = &B[0][cs]
    mov  %r12, %r10               # r10 = &A[i][0]
    lea  (%rbp,%r15,8), %r11      # r11 = &C[i][cs]

    vmulpd (%r11), %ymm3, %ymm6   # acc = beta * C
    vmulpd 32(%r11), %ymm3, %ymm7
    vmulpd 64(%r11), %ymm3, %ymm8
    vmulpd 96(%r11), %ymm3, %ymm9
    vmulpd 128(%r11), %ymm3, %ymm10
    vmulpd 160(%r11), %ymm3, %ymm11
    vmulpd 192(%r11), %ymm3, %ymm12
    vmulpd 224(%r11), %ymm3, %ymm13

    mov  %rdx, %rcx
    mov  %rdx, %rax
    shr  $1, %rcx                 # k loop unrolled by two: full pairs
    and  $1, %rax                 # flag: one leftover k
    test %rcx, %rcx
    jz   .Lfst_tail

.Lfst_pair:
    # -- k even --
    vbroadcastsd (%r10), %ymm4    # ymm4 = A[i][k]
    add  $8, %r10
    vmulpd %ymm2, %ymm4, %ymm4    # ymm4 = alpha * A[i][k]
    vmulpd (%rbx), %ymm4, %ymm5
    vaddpd %ymm5, %ymm6, %ymm6
    vmulpd 32(%rbx), %ymm4, %ymm5
    vaddpd %ymm5, %ymm7, %ymm7
    vmulpd 64(%rbx), %ymm4, %ymm5
    vaddpd %ymm5, %ymm8, %ymm8
    vmulpd 96(%rbx), %ymm4, %ymm5
    vaddpd %ymm5, %ymm9, %ymm9
    vmulpd 128(%rbx), %ymm4, %ymm5
    vaddpd %ymm5, %ymm10, %ymm10
    vmulpd 160(%rbx), %ymm4, %ymm5
    vaddpd %ymm5, %ymm11, %ymm11
    vmulpd 192(%rbx), %ymm4, %ymm5
    vaddpd %ymm5, %ymm12, %ymm12
    vmulpd 224(%rbx), %ymm4, %ymm5
    vaddpd %ymm5, %ymm13, %ymm13
    lea  (%rbx,%rsi,8), %rbx      # next B row
    # -- k odd --
    vbroadcastsd (%r10), %ymm15   # ymm15 = A[i][k+1]
    add  $8, %r10
    vmulpd %ymm2, %ymm15, %ymm15
    vmulpd (%rbx), %ymm15, %ymm14
    vaddpd %ymm14, %ymm6, %ymm6
    vmulpd 32(%rbx), %ymm15, %ymm14
    vaddpd %ymm14, %ymm7, %ymm7
    vmulpd 64(%rbx), %ymm15, %ymm14
    vaddpd %ymm14, %ymm8, %ymm8
    vmulpd 96(%rbx), %ymm15, %ymm14
    vaddpd %ymm14, %ymm9, %ymm9
    vmulpd 128(%rbx), %ymm15, %ymm14
    vaddpd %ymm14, %ymm10, %ymm10
    vmulpd 160(%rbx), %ymm15, %ymm14
    vaddpd %ymm14, %ymm11, %ymm11
    vmulpd 192(%rbx), %ymm15, %ymm14
    vaddpd %ymm14, %ymm12, %ymm12
    vmulpd 224(%rbx), %ymm15, %ymm14
    vaddpd %ymm14, %ymm13, %ymm13
    lea  (%rbx,%rsi,8), %rbx
    dec  %rcx
    jnz  .Lfst_pair

.Lfst_tail:
    test %rax, %rax
    jz   .Lfst_fin
    vbroadcastsd (%r10), %ymm15
    add  $8, %r10
    vmulpd %ymm2, %ymm15, %ymm15
    vmulpd (%rbx), %ymm15, %ymm14
    vaddpd %ymm14, %ymm6, %ymm6
    vmulpd 32(%rbx), %ymm15, %ymm14
    vaddpd %ymm14, %ymm7, %ymm7
    vmulpd 64(%rbx), %ymm15, %ymm14
    vaddpd %ymm14, %ymm8, %ymm8
    vmulpd 96(%rbx), %ymm15, %ymm14
    vaddpd %ymm14, %ymm9, %ymm9
    vmulpd 128(%rbx), %ymm15, %ymm14
    vaddpd %ymm14, %ymm10, %ymm10
    vmulpd 160(%rbx), %ymm15, %ymm14
    vaddpd %ymm14, %ymm11, %ymm11
    vmulpd 192(%rbx), %ymm15, %ymm14
    vaddpd %ymm14, %ymm12, %ymm12
    vmulpd 224(%rbx), %ymm15, %ymm14
    vaddpd %ymm14, %ymm13, %ymm13

.Lfst_fin:
    vmovupd %ymm6, (%r11)
    vmovupd %ymm7, 32(%r11)
    vmovupd %ymm8, 64(%r11)
    vmovupd %ymm9, 96(%r11)
    vmovupd %ymm10, 128(%r11)
    vmovupd %ymm11, 160(%r11)
    vmovupd %ymm12, 192(%r11)
    vmovupd %ymm13, 224(%r11)
    add  $32, %r15
    jmp  .Lstrip_head

    # ---------------- remaining < 32 columns of the row ----------------
.Lsmall:
    lea  (%rbp,%r15,8), %r11
    mov  %rax, %r9
    shr  $2, %r9                  # number of full 4-wide columns left (0..7)
    jz   .Lss_scalar
.Lss_vec:
    lea  (%r13,%r15,8), %rbx
    mov  %r12, %r10
    vmulpd (%r11), %ymm3, %ymm6   # ymm6 = beta * C[i][cs .. cs+3]
    mov  %rdx, %rcx
.Lss_k:
    vbroadcastsd (%r10), %ymm4
    add  $8, %r10
    vmulpd %ymm2, %ymm4, %ymm4
    vmulpd (%rbx), %ymm4, %ymm5
    vaddpd %ymm5, %ymm6, %ymm6
    lea  (%rbx,%rsi,8), %rbx
    dec  %rcx
    jnz  .Lss_k
    vmovupd %ymm6, (%r11)
    add  $32, %r11
    add  $4, %r15
    dec  %r9
    jnz  .Lss_vec

.Lss_scalar:
    mov  %rsi, %rax
    sub  %r15, %rax
    and  $3, %rax                 # columns without a full vector (0..3)
    jz   .Lrow_end
    mov  %rax, %r9
.Lss_sloop:
    lea  (%r13,%r15,8), %rbx      # rbx = &B[0][j]
    mov  %r12, %r10
    vmovsd (%r11), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4    # xmm4 = beta * C[i][j]
    mov  %rdx, %rax
.Lss_sk:
    vmovsd (%r10), %xmm5
    vmulsd %xmm0, %xmm5, %xmm5    # xmm5 = alpha * A[i][k]
    vmulsd (%rbx), %xmm5, %xmm5   # xmm5 *= B[k][j]
    vaddsd %xmm5, %xmm4, %xmm4
    add  $8, %r10
    lea  (%rbx,%rsi,8), %rbx
    dec  %rax
    jnz  .Lss_sk
    vmovsd %xmm4, (%r11)
    add  $8, %r11
    inc  %r15
    dec  %r9
    jnz  .Lss_sloop

.Lrow_end:
    lea  (%rbp,%rsi,8), %rbp      # advance to next C row
    lea  (%r12,%rdx,8), %r12      # advance to next A row
    dec  %rdi
    jnz  .Lrow_loop

    vzeroupper
    add  $16, %rsp
    pop  %r15
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
