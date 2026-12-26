# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# System V AMD64 calling convention:
#   n     -> rdi      A     -> rsi     tmp  -> rcx     x -> r8
#   alpha -> xmm0     B     -> rdx     y    -> r9
#   beta  -> xmm1
#
# Computes, for each row i:
#   tmp[i] = sum_j A[i][j] * x[j]
#   y[i]   = alpha * tmp[i] + beta * (sum_j B[i][j] * x[j])

    .text
    .globl  gesummv
    .type   gesummv, @function
    .align  16
gesummv:
    push    %rbx                        # callee-saved, used to hold x base
    sub     $16, %rsp                   # space for alpha / beta on the stack
    vmovsd  %xmm0, (%rsp)               # save alpha
    vmovsd  %xmm1, 8(%rsp)              # save beta
    mov     %r8, %rbx                   # rbx = x (base pointer, restored per row)

    xor     %r10d, %r10d                # r10 = i = 0

.Lrow:
    mov     %rbx, %r8                   # r8 = running x pointer for this row
    mov     %rdi, %rax                  # rax = remaining j count = n

    vxorpd  %ymm4, %ymm4, %ymm4         # acc for A-row dot product
    vxorpd  %ymm6, %ymm6, %ymm6         # acc for B-row dot product

    # ---- vectorized main loop: 4 doubles per iteration ----
.Lvec:
    cmp     $4, %rax
    jl      .Ltail
    vmovupd (%r8),  %ymm0               # x[j .. j+3]
    vmovupd (%rsi), %ymm1               # A[i][j .. j+3]
    vmovupd (%rdx), %ymm2               # B[i][j .. j+3]
    add     $32, %r8
    vmulpd  %ymm1, %ymm0, %ymm1         # A-row * x
    vmulpd  %ymm2, %ymm0, %ymm2         # B-row * x
    add     $32, %rsi
    add     $32, %rdx
    vaddpd  %ymm1, %ymm4, %ymm4         # accumulate A part
    vaddpd  %ymm2, %ymm6, %ymm6         # accumulate B part
    sub     $4, %rax
    jmp     .Lvec

    # ---- scalar tail (0..3 elements, also covers n < 4) ----
.Ltail:
    test    %rax, %rax
    je      .Lhsum
.Lsc:
    vmovsd  (%r8),  %xmm0               # x[j]
    vmulsd  (%rsi), %xmm0, %xmm0        # A[i][j] * x[j]
    vmulsd  (%rdx), %xmm0, %xmm1        # B[i][j] * x[j]
    add     $8, %r8
    add     $8, %rsi
    add     $8, %rdx
    vaddsd  %xmm0, %xmm4, %xmm4         # accumulate into low lanes
    vaddsd  %xmm1, %xmm6, %ymm6         # accumulate into low lanes
    dec     %rax
    jne     .Lsc

    # ---- horizontal reduction of the 4-lane accumulators ----
.Lhsum:
    vextractf128 $1, %ymm4, %xmm2
    vaddpd  %xmm2, %xmm4, %xmm4         # [a0+a2, a1+a3]
    vextractf128 $1, %ymm6, %xmm2
    vaddpd  %xmm2, %ymm6, %xmm6         # [b0+b2, b1+b3]
    vunpckhpd %xmm4, %xmm4, %xmm2       # replicate high lane of A-sum
    vunpckhpd %xmm6, %xmm6, %xmm2       # (reuse xmm2 after A reduction done)
    vaddsd  %xmm2, %xmm4, %xmm4         # xmm4 = sumA (tmp value, raw)
    vunpckhpd %xmm6, %xmm6, %xmm2
    vaddsd  %xmm2, %xmm6, %xmm6         # xmm6 = sumB (raw)

    # ---- combine: tmp[i] = sumA ; y[i] = alpha*sumA + beta*sumB ----
    vmovsd  %xmm4, (%rcx,%r10,8)        # tmp[i] = raw A dot product
    vmulsd  (%rsp), %xmm4, %xmm4        # alpha * tmp[i]
    vmulsd  8(%rsp), %xmm6, %xmm6       # beta * raw B dot product
    vaddsd  %xmm6, %xmm4, %xmm4         # y[i]
    vmovsd  %xmm4, (%r9,%r10,8)         # store y[i]

    inc     %r10
    cmp     %rdi, %r10
    jb      .Lrow

    add     $16, %rsp
    pop     %rbx
    vzeroupper
    ret
