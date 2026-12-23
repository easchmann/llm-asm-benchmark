# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# System V AMD64 calling convention:
#   n     -> rdi      A     -> rsi     tmp  -> rcx     x -> r8
#   alpha -> xmm0     B     -> rdx     y    -> r9
#   beta  -> xmm1
#
# For each row i:
#   tmp[i] = sum_j A[i][j] * x[j]
#   y[i]   = alpha * tmp[i] + beta * (sum_j B[i][j] * x[j])
#
# Register usage inside the loop (fixed, never confused):
#   r12 = running A pointer (advances continuously across rows)
#   r13 = running B pointer (advances continuously across rows)
#   rbx = x base, r11 = running x pointer (restarted every row)
#   r14 = tmp base, rbp = y base, r10 = row index i, rdi = n, rax = remaining

    .text
    .globl  gesummv
    .type   gesummv, @function
    .p2align 4
gesummv:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    sub     $16, %rsp                 # alpha at (%rsp), beta at 8(%rsp)

    mov     %rsi, %r12                # r12 = A
    mov     %rdx, %r13                # r13 = B
    mov     %rcx, %r14                # r14 = tmp
    mov     %r8,  %rbx                # rbx = x base
    mov     %r9,  %rbp                # rbp = y base
    vmovsd  %xmm0, (%rsp)             # save alpha
    vmovsd  %xmm1, 8(%rsp)            # save beta

    xor     %r10d, %r10d              # i = 0

.Lrow:
    mov     %rbx, %r11                # r11 = running x pointer for this row
    mov     %rdi, %rax                # rax = remaining element count

    vxorpd  %ymm4, %ymm4, %ymm4       # 4-lane accumulator for A row
    vxorpd  %ymm6, %ymm6, %ymm6       # 4-lane accumulator for B row
    vxorpd  %xmm5, %xmm5, %xmm5       # scalar accumulator for A tail
    vxorpd  %xmm7, %xmm7, %xmm7       # scalar accumulator for B tail

    # ---- vectorized main loop: 4 doubles per iteration ----
.Lvec:
    cmp     $4, %rax
    jl      .Ltail
    vmovupd (%r11), %ymm0             # x[j .. j+3]
    vmovupd (%r12), %ymm1             # A[i][j .. j+3]
    vmovupd (%r13), %ymm2             # B[i][j .. j+3]
    vmulpd  %ymm0, %ymm1, %ymm1       # A row * x
    vmulpd  %ymm0, %ymm2, %ymm2       # B row * x
    vaddpd  %ymm1, %ymm4, %ymm4       # accumulate A part
    vaddpd  %ymm2, %ymm6, %ymm6       # accumulate B part
    add     $32, %r11
    add     $32, %r12
    add     $32, %r13
    sub     $4, %rax
    jmp     .Lvec

    # ---- scalar tail (0..3 elements, also covers n < 4) ----
.Ltail:
    test    %rax, %rax
    je      .Lhsum
.Lsc:
    vmovsd  (%r11), %xmm0             # x[j]
    vmulsd  (%r12), %xmm0, %xmm0      # A[i][j] * x[j]
    vmulsd  (%r13), %xmm0, %xmm1      # B[i][j] * x[j]
    vaddsd  %xmm0, %xmm5, %xmm5       # accumulate A tail
    vaddsd  %xmm1, %xmm7, %xmm7       # accumulate B tail
    add     $8, %r11
    add     $8, %r12
    add     $8, %r13
    dec     %rax
    jne     .Lsc

    # ---- horizontal reduction of the 4-lane accumulators ----
.Lhsum:
    vextractf128 $1, %ymm4, %xmm0
    vaddpd  %xmm0, %xmm4, %xmm4       # xmm4 = [a0+a2, a1+a3]
    vunpckhpd %xmm4, %xmm4, %xmm0     # xmm0 = a1+a3
    vaddsd  %xmm0, %xmm4, %xmm4       # xmm4 = full A dot product (vector part)

    vextractf128 $1, %ymm6, %xmm1
    vaddpd  %xmm1, %xmm6, %xmm6       # xmm6 = [b0+b2, b1+b3]
    vunpckhpd %xmm6, %xmm6, %xmm1     # xmm1 = b1+b3
    vaddsd  %xmm1, %xmm6, %xmm6       # xmm6 = full B dot product (vector part)

    # fold in the scalar tail sums
    vaddsd  %xmm5, %xmm4, %xmm4       # sumA
    vaddsd  %xmm7, %xmm6, %xmm6       # sumB

    # ---- combine: tmp[i] = sumA ; y[i] = alpha*sumA + beta*sumB ----
    vmovsd  %xmm4, (%r14,%r10,8)      # tmp[i] = A dot product
    vmulsd  (%rsp), %xmm4, %xmm4      # alpha * tmp[i]
    vmulsd  8(%rsp), %xmm6, %xmm6     # beta * B dot product
    vaddsd  %xmm6, %xmm4, %xmm4       # y[i]
    vmovsd  %xmm4, (%rbp,%r10,8)      # store y[i]

    inc     %r10
    cmp     %rdi, %r10
    jb      .Lrow

    add     $16, %rsp
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    vzeroupper
    ret

    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
