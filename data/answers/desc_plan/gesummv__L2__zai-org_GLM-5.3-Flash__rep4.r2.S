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
# Entry state (SysV): integer args in rdi,rsi,rdx,rcx,r8,r9, fp args in
# xmm0,xmm1 (the double args do not consume integer regs or stack), and
# the 7th argument y is the first stack argument:
#   rdi = n      xmm0 = alpha   rdx = A   rcx = B
#   rsi = A?? no: rsi = B's neighbourhood -- exact mapping:
#   rdi=n, rsi=(unused here, 2nd int arg is alpha's slot? no: alpha is fp)
#   Mapping: n->rdi, alpha->xmm0, beta->xmm1, A->rdx, B->rcx,
#            tmp->r8, x->r9, y->8(%rsp)
#
# Internal registers:
#   rsi = n, rdi = n & ~3 (vector-loop exclusive bound), r11 = 8*n (row stride)
#   r10 = i (outer counter), rax = j (inner counter)
#   rdx = current row of A, rcx = current row of B, r9 = x base, r8 = y ptr
#   ymm0 = alpha splat, ymm1 = beta splat, ymm2/yimm3 = accA/accB
#   ymm4/ymm5/ymm6 = loads, xmm7 = reduction scratch

    .text
    .globl gesummv

gesummv:
    mov     %rdi, %rsi              # rsi = n

    # rdi = n & ~3 -> exclusive element bound of the vector inner loop
    mov     %rsi, %rdi
    and     $~3, %rdi

    # r11 = 8*n -> row stride of A and B in bytes
    mov     %rsi, %r11
    shl     $3, %r11

    # y pointer (7th argument, first stack slot above return address)
    mov     8(%rsp), %r8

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

    vmovupd (%rdx,%rax,8), %ymm4        # A[i*n+j .. j+3]
    vmovupd (%r9,%rax,8),  %ymm5        # x[j .. j+3]
    vfmadd231pd %ymm5, %ymm4, %ymm2     # accA += A*x
    vmovupd (%rcx,%rax,8), %ymm6        # B[i*n+j .. j+3]
    vfmadd231pd %ymm5, %ymm6, %ymm3     # accB += B*x (x load reused)

    add     $4, %rax
    jmp     .Lvec

.Lvec_done:
    # scalar remainder: j in [rdi, n), at most 3 iterations
.Lrem:
    cmp     %rsi, %rax
    jae     .Lrem_done

    vmovsd  (%rdx,%rax,8), %xmm4        # A[i*n+j]
    vmovsd  (%r9,%rax,8),  %xmm5        # x[j]
    vfmadd231sd %xmm5, %xmm4, %xmm2     # accA lane 0 (upper lanes preserved)
    vmovsd  (%rcx,%rax,8), %xmm4        # B[i*n+j]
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
    vmovsd  %xmm5, (%r8)                # store y[i]

    add     %r11, %rdx                  # advance A row pointer
    add     %r11, %rcx                  # advance B row pointer
    add     $8, %r8                     # advance y pointer
    inc     %r10
    cmp     %rsi, %r10
    jb      .Louter

    ret
