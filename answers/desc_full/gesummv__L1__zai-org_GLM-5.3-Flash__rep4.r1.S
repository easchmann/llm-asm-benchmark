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

    vxorpd  %ymm4, %ymm4, %ymm4         # 4-lane acc for A-row dot product
    vxorpd  %ymm6, %ymm6, %ymm6         # 4-lane acc for B-row dot product
    vxorpd  %xmm5, %xmm5, %xmm5         # scalar acc for A tail
    vxorpd  %xmm7, %xmm7, %xmm7         # scalar acc for B tail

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
    # Accumulate into separate scalar registers so the partial sums
    # still living in the upper lanes of ymm4 / ymm6 are untouched.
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
    vaddsd  %xmm0, %xmm5, %xmm5         # accumulate A tail
    vaddsd  %xmm1, %xmm7, %xmm7         # accumulate B tail
    dec     %rax
    jne     .Lsc

    # ---- horizontal reduction of the 4-lane accumulators ----
.Lhsum:
    vextractf128 $1, %ymm4, %xmm0
    vaddpd  %xmm0, %xmm4, %xmm4         # xmm4 = [a0+a2, a1+a3]
    vunpckhpd %xmm4, %xmm4, %xmm0       # xmm0 = a1+a3
    vaddsd  %xmm0, %xmm4, %xmm4         # xmm4 = full A dot product (vector part)

    vextractf128 $1, %ymm6, %xmm0
    vaddpd  %xmm0, %xmm6, %xmm6         # xmm6 = [b0+b2, b1+b3]
    vunpckhpd %xmm6, %xmm6, %xmm0       # xmm0 = b1+b3
    vaddsd  %xmm0, %xmm6, %xmm6         # xmm6 = full B dot product (vector part)

    # fold in the scalar tail sums
    vaddsd  %xmm5, %xmm4, %xmm4         # sumA
    vaddsd  %xmm7, %xmm6, %xmm6         # sumB

    # ---- combine: tmp[i] = sumA ; y[i] = alpha*sumA + beta*sumB ----
    vmovsd  %xmm4, (%rcx,%r10,8)        # tmp[i] = A dot product
    vmulsd  (%rsp), %xmm4, %xmm4        # alpha * tmp[i]
    vmulsd  8(%rsp), %xmm6, %xmm6       # beta * B dot product
    vaddsd  %xmm6, %xmm4, %xmm4         # y[i]
    vmovsd  %xmm4, (%r9,%r10,8)         # store y[i]

    inc     %r10
    cmp     %rdi, %r10
    jb      .Lrow

    add     $16, %rsp
    pop     %rbx
    vzeroupper
    ret
