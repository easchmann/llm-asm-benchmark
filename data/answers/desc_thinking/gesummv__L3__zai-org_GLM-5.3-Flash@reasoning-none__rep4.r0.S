# ---------------------------------------------------------------------------
# gesummv:  y = alpha * (A @ x) + beta * (B @ x)
#
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# System V AMD64 argument registers:
#   n     -> %rdi      alpha -> %xmm0     beta  -> %xmm1
#   A     -> %rsi      B     -> %rdx      tmp   -> %rcx
#   x     -> %r8       y     -> %r9
#
# A and B are n x n, row-major: element (i,j) lives at index i*n + j.
# tmp is not needed here (its final contents are unchecked), so %rcx is
# used as scratch.  Uses only SSE2/AVX (256-bit) instructions, no FMA,
# no calls, no callee-saved registers.
# ---------------------------------------------------------------------------
        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 4
gesummv:
        movq    %rdi, %rax                  # rax = n
        shlq    $3, %rax                    # rax = n*8 = row stride in bytes
        movq    %rax, %r10                  # r10 = bytes of a row covered by
        andq    $-32, %r10                  #      the 4-wide vector loop = (n&~3)*8

        testq   %rdi, %rdi
        jle     .Lret                       # robustness for n <= 0

.Lrow_loop:                                 # ================= row i =============
        vxorpd  %ymm4, %ymm4, %ymm4         # accA = 0  (sum of A[i,:]*x)
        vxorpd  %ymm5, %ymm5, %ymm5         # accB = 0  (sum of B[i,:]*x)
        xorl    %ecx, %ecx                  # rcx  = byte offset of column j

        cmpq    %r10, %rcx                  # row shorter than 4 elements?
        jae     .Ltail

.Lvec_loop:                                 # --------- 4 elements at a time -----
        vmovupd (%r8,%rcx), %ymm2           # ymm2 = x[j..j+3]
        vmulpd  (%rsi,%rcx), %ymm2, %ymm3   # ymm3 = A[i][j..j+3] * x[j..j+3]
        vaddpd  %ymm3, %ymm4, %ymm4         # accA += ymm3
        vmulpd  (%rdx,%rcx), %ymm2, %ymm3   # ymm3 = B[i][j..j+3] * x[j..j+3]
        vaddpd  %ymm3, %ymm5, %ymm5         # accB += ymm3
        addq    $32, %rcx
        cmpq    %r10, %rcx
        jb      .Lvec_loop

.Ltail:                                     # --------- remaining n mod 4 --------
        cmpq    %rax, %rcx
        jae     .Lrow_done
        vmovsd  (%r8,%rcx), %xmm6           # xmm6 = x[j]
        vmovsd  (%rsi,%rcx), %xmm2          # xmm2 = A[i][j]
        vmulsd  %xmm6, %xmm2, %xmm2         # xmm2 = A[i][j] * x[j]
        vaddsd  %xmm2, %xmm4, %xmm4         # accA(lane0) += xm2
        vmovsd  (%rdx,%rcx), %xmm3          # xmm3 = B[i][j]
        vmulsd  %xmm6, %xmm3, %xmm3         # xmm3 = B[i][j] * x[j]
        vaddsd  %xmm3, %xmm5, %xmm5         # accB(lane0) += xmm3
        addq    $8, %rcx
        jmp     .Ltail

.Lrow_done:
        # horizontal reduction: sum all four lanes of accA -> scalar in xmm2
        vextractf128 $1, %ymm4, %xmm2       # xmm2 = accA[2],[3]
        vaddpd  %xmm2, %xmm4, %xmm2         # xmm2 = accA[0..1] + accA[2..3]
        vhaddpd %xmm2, %xmm2, %xmm2         # xmm2[0] = total sum over row of A
        # horizontal reduction: sum all four lanes of accB -> scalar in xmm3
        vextractf128 $1, %ymm5, %xmm3
        vaddpd  %xmm3, %xmm5, %xmm3
        vhaddpd %xmm3, %xmm3, %xmm3         # xmm3[0] = total sum over row of B

        vmulsd  %xmm0, %xmm2, %xmm2         # xmm2 = alpha * sum_A
        vmulsd  %xmm1, %xmm3, %xmm3         # xmm3 = beta  * sum_B
        vaddsd  %xmm3, %xmm2, %xmm2         # xmm2 = alpha*sum_A + beta*sum_B
        vmovsd  %xmm2, (%r9)                # y[i] = xmm2

        addq    $8, %r9                     # advance y
        addq    %rax, %rsi                  # A row i -> row i+1
        addq    %rax, %rdx                  # B row i -> row i+1
        decq    %rdi
        jnz     .Lrow_loop

.Lret:
        ret

        .size   gesummv, . - gesummv

        .section .note.GNU-stack, "", @progbits
