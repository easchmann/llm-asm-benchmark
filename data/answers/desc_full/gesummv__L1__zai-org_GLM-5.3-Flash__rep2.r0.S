# void gesummv(long n, double alpha, double beta,
#               const double *A, const double *B,
#               double *tmp, const double *x, double *y)
#
# System V AMD64: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y
#
# For each row i (0-based, n>=1):
#   tmp[i] = sum_j A[i*n+j] * x[j]
#   y[i]   = sum_j B[i*n+j] * x[j]      (dot product written directly to y[i])
#   y[i]   = alpha*tmp[i] + beta*y[i]
#
# Uses AVX (256-bit) unaligned loads, no FMA required, no AVX-512.

    .text
    .globl gesummv
    .p2align 4

gesummv:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # rbx = n * 8  (bytes per row / total bytes of vectors)
    mov  %rdi, %rbx
    shl  $3, %rbx

    # keep alpha and beta in scratch registers
    vmovapd %xmm0, %xmm15        # xmm15 = alpha
    vmovapd %xmm1, %xmm14        # xmm14 = beta

    mov  %rsi, %r10              # r10 = A row pointer (will advance by row)
    mov  %rdx, %r11              # r11 = B row pointer (will advance by row)
    lea  (%r9,%rbx), %r15        # r15 = one-past-end of y

.Lrow_loop:
    # Per row: r10 -> current A row, r11 -> current B row,
    #          r8  -> x base, rcx -> &tmp[i], r9 -> &y[i]
    vxorpd %ymm0, %ymm0, %ymm0   # accA (A-row dot product), 4 lanes
    vxorpd %ymm1, %ymm1, %ymm1   # accB (B-row dot product), 4 lanes
    xor  %rax, %rax              # rax = byte offset j within the row

.Lvec_loop:
    lea  32(%rax), %r14
    cmp  %rbx, %r14
    ja   .Ltail                  # fewer than 4 elements left
    vmovupd (%r10,%rax), %ymm2   # A[i*n + j .. j+3]
    vmovupd (%r11,%rax), %ymm3   # B[i*n + j .. j+3]
    vmovupd (%r8,%rax),  %ymm4   # x[j .. j+3]
    vmulpd  %ymm4, %ymm2, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  %ymm4, %ymm3, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    add  $32, %rax
    jmp  .Lvec_loop

.Ltail:
    cmp  %rbx, %rax
    jae  .Lrow_done              # all n elements processed
    vmovsd (%r10,%rax), %xmm2    # A[i*n + j]
    vmovsd (%r11,%rax), %xmm3    # B[i*n + j]
    vmovsd (%r8,%rax),  %xmm4    # x[j]
    vmulsd %xmm4, %xmm2, %xmm5
    vaddsd %xmm5, %xmm0, %xmm0
    vmulsd %xmm4, %xmm3, %xmm5
    vaddsd %xmm5, %xmm1, %xmm1
    add  $8, %rax
    jmp  .Ltail

.Lrow_done:
    # horizontal reduction of accA -> tmp[i]
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0  # lane 0 = total sum
    vmovsd  %xmm0, (%rcx)

    # horizontal reduction of accB
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1  # lane 0 = total sum  -> provisional y[i]

    # y[i] = alpha * tmp[i] + beta * y[i]
    vmulsd %xmm0, %xmm15, %xmm2  # xmm2 = alpha * tmp[i]
    vmulsd %xmm1, %xmm14, %xmm1  # xmm1 = beta * (B-row dot)
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r9)

    # advance row pointers, output pointers
    add  $8, %r9
    add  $8, %rcx
    add  %rbx, %r10
    add  %rbx, %r11
    cmp  %r15, %r9
    jb   .Lrow_loop

    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

    .size gesummv, .-gesummv
