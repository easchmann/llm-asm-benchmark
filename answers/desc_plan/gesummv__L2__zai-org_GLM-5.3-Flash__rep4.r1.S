# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# Computes y = alpha*A*x + beta*B*x elementwise:
#   for i in 0..n-1:
#       y[i] = alpha * sum_j A[i*n+j]*x[j] + beta * sum_j B[i*n+j]*x[j]
#
# One fused pass over row i of A and B, 4 doubles per AVX2/FMA iteration;
# scalar remainder handles n mod 4 leftover elements. tmp is not used.
# Only caller-saved registers are touched; the epilogue is a plain ret.
#
# Entry state (SysV): integer args in order rdi,rsi,rdx,rcx,r8,r9 and
# fp args in xmm0,xmm1 (they do not consume integer regs or stack):
#   rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y

    .text
    .globl gesummv

gesummv:
    mov     %rdi, %rcx              # rcx = n (tmp pointer discarded; unused)

    # rdi = n & ~3 -> exclusive element bound of the vector inner loop
    mov     %rcx, %rax
    and     $~3, %rax
    mov     %rax, %rdi

    # r11 = 8*n -> row stride of A and B in bytes
    mov     %rcx, %r11
    shl     $3, %r11

    # alpha and beta splats (low xmm lane also serves as scalar alpha/beta)
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm1, %ymm1

    xor     %r10d, %r10d            # i = 0

.Louter:
    vxorpd  %ymm2, %ymm2, %ymm2     # accA = partial sums for A*x
    vxorpd  %ymm3, %ymm3, %ymm3     # accB = partial sums for B*x
    xor     %eax, %eax              # j = 0

.Lvec:
    cmp     %rdi, %rax
    jae     .Lvec_done

    vmovupd (%rsi,%rax,8), %ymm4        # A[i*n+j .. j+3]
    vmovupd (%r8,%rax,8),  %ymm5        # x[j .. j+3]
    vfmadd231pd %ymm5, %ymm4, %ymm2     # accA += A*x
    vmovupd (%rdx,%rax,8), %ymm6        # B[i*n+j .. j+3]
    vfmadd231pd %ymm5, %ymm6, %ymm3     # accB += B*x (x load reused)

    add     $4, %rax
    jmp     .Lvec

.Lvec_done:
    # scalar remainder: j in [rdi, n), at most 3 iterations
.Lrem:
    cmp     %rcx, %rax
    jae     .Lrem_done

    vmovsd  (%rsi,%rax,8), %xmm4        # A[i*n+j]
    vmovsd  (%r8,%rax,8),  %xmm5        # x[j]
    vfmadd231sd %xmm5, %xmm4, %xmm2     # accA lane 0 (upper lanes preserved)
    vmovsd  (%rdx,%rax,8), %xmm4        # B[i*n+j]
    vfmadd231sd %xmm5, %xmm4, %xmm3     # accB lane 0

    inc     %rax
    jmp     .Lrem

.Lrem_done:
    # horizontal reduction of accA (4 lanes -> xmm2 low lane)
    vextractf128 $1, %ymm2, %xmm7
    vaddpd  %xmm7, %xmm2, %xmm2         # (p0+p2, p1+p3)
    vunpckhpd %xmm2, %xmm2, %xmm7       # high lane into low position
    vaddsd  %xmm7, %xmm2, %xmm2         # full dot product
    # horizontal reduction of accB (4 lanes -> xmm3 low lane)
    vextractf128 $1, %ymm3, %xmm7
    vaddpd  %xmm7, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm7
    vaddsd  %xmm7, %xmm3, %xmm3

    # y[i] = alpha*dotA + beta*dotB
    vmulsd  %xmm3, %xmm1, %xmm5         # beta * dotB
    vfmadd231sd %xmm2, %xmm0, %xmm5     # + alpha * dotA
    vmovsd  %xmm5, (%r9)                # store y[i]

    add     %r11, %rsi                  # advance A row pointer
    add     %r11, %rdx                  # advance B row pointer
    add     $8, %r9                     # advance y pointer
    inc     %r10
    cmp     %rcx, %r10
    jb      .Louter

    ret
