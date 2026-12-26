# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V AMD64 args:
#   rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
#   rcx = C, r8 = A, r9 = B
#
# Computes C = alpha*A*B + beta*C  (row-major).
# Uses AVX (VEX) instructions, no AVX-512, no calls.

    .text
    .globl  gemm
    .type   gemm, @function

gemm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp                # keep stack 16-byte aligned

    # --- set up persistent state ---
    mov     %r8,  %rbx              # rbx = current A row pointer
    mov     %rcx, %rbp              # rbp = current C row pointer
    mov     %r9,  %r12              # r12 = B base
    mov     %rsi, %r14              # r14 = nj
    mov     %rsi, %r13
    shl     $3,  %r13               # r13 = strideB / stride of C row = 8*nj

    # --- detect alpha == 0.0 and beta == 0.0 (avoid NaN*0 on C entries) ---
    vxorpd  %xmm2, %xmm2, %xmm2
    vucomisd %xmm2, %xmm1           # compare beta with 0
    sete    %al
    setnp   %cl
    and     %cl,  %al               # ZF && !PF  => beta == 0 (not NaN)
    movzbl  %al,  %r9d              # r9 = betaIsZero flag

    vucomisd %xmm2, %xmm0           # compare alpha with 0
    sete    %al
    setnp   %cl
    and     %cl,  %al
    movzbl  %al,  %r8d              # r8 = alphaIsZero

    vbroadcastsd %xmm0, %ymm6       # ymm6 = alpha broadcast (AVX2 reg form)
    vbroadcastsd %xmm1, %ymm7       # ymm7 = beta  broadcast

    # --- main loop over rows i ---
.Li_loop:
    test    %rdi, %rdi
    jz      .Ldone
    mov     %r14, %r15              # r15 = remaining columns (nj)
    xor     %r11d, %r11d            # r11 = byte offset within current C row

.Ljblock:
    cmp     $4, %r15
    jl      .Ltail

    # ---------- vector block of 4 columns ----------
    test    %r9, %r9                # beta == 0?
    jnz     .LnoBetaV
    vmovupd (%rbp,%r11,1), %ymm3    # ymm3 = beta * C[i, j..j+3]
    vmulpd  %ymm7, %ymm3, %ymm3
    jmp     .LhaveBetaV
.LnoBetaV:
    vxorpd  %ymm3, %ymm3, %ymm3     # ymm3 = 0
.LhaveBetaV:
    vxorpd  %ymm0, %ymm0, %ymm0     # ymm0 = accumulator (sum of a*b)

    test    %r8, %r8                # alpha == 0? then skip k loop
    jnz     .LskipKV

    mov     %rdx, %rcx              # rcx = nk
    mov     %rbx, %rsi              # rsi = &A[i,0]
    lea     (%r12,%r11,1), %r10     # r10 = &B[0, j]
.Lkloop:
    vbroadcastsd (%rsi), %ymm1      # ymm1 = A[i,k]
    vmovupd (%r10), %ymm2           # ymm2 = B[k, j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1     # ymm1 = A[i,k] * B[k, j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $8, %rsi
    add     %r13, %r10              # next row of B (stride 8*nj)
    dec     %rcx
    jnz     .Lkloop

.LskipKV:
    vmulpd  %ymm6, %ymm0, %ymm0     # acc *= alpha
    vaddpd  %ymm3, %ymm0, %ymm0     # acc += beta * C[i, j..j+3]
    vmovupd %ymm0, (%rbp,%r11,1)
    add     $32, %r11
    sub     $4, %r15
    jmp     .Ljblock

    # ---------- scalar tail (up to 3 remaining columns) ----------
.Ltail:
    test    %r15, %r15
    jz      .Lrowdone
.Ltailloop:
    test    %r9, %r9                # beta == 0?
    jnz     .LnoBetaS
    vmovsd  (%rbp,%r11,1), %xmm3    # xmm3 = C[i,j]
    vmulsd  %xmm7, %xmm3, %xmm3     # xmm3 = beta * C[i,j]
    jmp     .LhaveBetaS
.LnoBetaS:
    vxorpd  %xmm3, %xmm3, %xmm3
.LhaveBetaS:
    vxorpd  %xmm4, %xmm4, %xmm4     # xmm4 = accumulator

    test    %r8, %r8                # alpha == 0? then skip k loop
    jnz     .LskipKS

    mov     %rdx, %rcx              # rcx = nk
    mov     %rbx, %rsi              # rsi = &A[i,0]
    lea     (%r12,%r11,1), %r10     # r10 = &B[0, j]
.Lksloop:
    vmovsd  (%rsi), %xmm5           # xmm5 = A[i,k]
    vmulsd  (%r10), %xmm5, %xmm5    # xmm5 = A[i,k] * B[k,j]
    vaddsd  %xmm5, %xmm4, %xmm4
    add     $8, %rsi
    add     %r13, %r10
    dec     %rcx
    jnz     .Lksloop

.LskipKS:
    vmulsd  %xmm6, %xmm4, %xmm4     # acc *= alpha
    vaddsd  %xmm4, %xmm3, %xmm3     # acc += beta * C[i,j]
    vmovsd  %xmm3, (%rbp,%r11,1)
    add     $8, %r11
    dec     %r15
    jnz     .Ltailloop

    # ---------- advance to next row ----------
.Lrowdone:
    lea     (%rbx,%rdx,8), %rbx     # A row pointer += 8*nk
    add     %r13, %rbp              # C row pointer += 8*nj
    dec     %rdi
    jnz     .Li_loop

.Ldone:
    vzeroupper
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   gemm, .-gemm
