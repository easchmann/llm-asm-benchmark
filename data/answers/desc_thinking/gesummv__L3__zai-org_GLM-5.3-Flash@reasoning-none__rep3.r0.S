# ---------------------------------------------------------------------------
# gesummv.S -- y = alpha * (A @ x) + beta * (B @ x)
#
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# A, B: n x n row-major doubles ((i,j) at i*n + j); tmp, x, y: n doubles.
# For every row i:  tmp[i] = sum_j A[i][j]*x[j]
#                   y[i]   = alpha*tmp[i] + beta*sum_j B[i][j]*x[j]
#
# GNU as, AT&T syntax, x86-64 System V (Linux).
#   n -> %rdi   alpha -> %xmm0   beta  -> %xmm1
#   A -> %rsi   B     -> %rdx    tmp   -> %rcx   x -> %r8   y -> %r9
#
# Leaf routine (no calls). Uses only VEX (AVX) instructions, no AVX-512.
# Clobbers: rax, rcx, rdx, rsi, r10, xmm0-4 + saved xmm9/xmm10, ymm0-6.
# Callee-saved rbx, r12 are saved/restored.
# ---------------------------------------------------------------------------

        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 4
gesummv:
        push    %rbx
        push    %r12

        vmovapd %xmm0, %xmm9            # alpha, needed at the very end
        vmovapd %xmm1, %xmm10           # beta,  needed at the very end

        # %r12 = x + 8*n      -- one past end of x (scalar-tail limit)
        lea     (%r8,%rdi,8), %r12
        # %rbx = x + 8*(n & ~7)  -- limit of the vectorized main loop
        mov     %rdi, %rbx
        and     $-8, %rbx
        lea     (%r8,%rbx,8), %rbx

        mov     %rdi, %rax              # %rax = rows left to process

.Lrow:                                  # %rsi / %rdx = start of row i of A / B
        mov     %r8, %r10               # walk x from its base each row
        vxorpd  %ymm3, %ymm3, %ymm3     # accA0 = 0
        vxorpd  %ymm4, %ymm4, %ymm4     # accB0 = 0
        vxorpd  %ymm5, %ymm5, %ymm5     # accA1 = 0
        vxorpd  %ymm6, %ymm6, %ymm6     # accB1 = 0

        cmp     %rbx, %r10
        jae     .Lreduce                # no full 8-element blocks -> reduce 0

        .p2align 4
.Lvec:                                  # 8 elements per iteration
        vmovupd (%r10), %ymm0           # x[j..j+3]
        vmovupd 32(%r10), %ymm2         # x[j+4..j+7]

        vmovupd (%rsi), %ymm1           # A[i][j..j+3]
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm3, %ymm3
        vmovupd (%rdx), %ymm1           # B[i][j..j+3]
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm4, %ymm4

        vmovupd 32(%rsi), %ymm1         # A[i][j+4..j+7]
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm5, %ymm5
        vmovupd 32(%rdx), %ymm1         # B[i][j+4..j+7]
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm6, %ymm6

        add     $64, %r10
        add     $64, %rsi
        add     $64, %rdx
        cmp     %rbx, %r10
        jb      .Lvec

.Lreduce:                               # fold the vector accumulators
        vextractf128 $1, %ymm3, %xmm0   # [a2+a3?] -> pair the lane sums
        vaddpd  %xmm3, %xmm0, %xmm0     # low = a0+a2, high = a1+a3
        vhaddpd %xmm0, %xmm0, %xmm0     # horizontal sum of the two pairs
        vextractf128 $1, %ymm5, %xmm1
        vaddpd  %xmm5, %xmm1, %xmm1
        vhaddpd %xmm1, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0     # %xmm0 = sum A[i][j]*x[j]

        vextractf128 $1, %ymm4, %xmm2
        vaddpd  %xmm4, %xmm2, %xmm2
        vhaddpd %xmm2, %xmm2, %xmm2
        vextractf128 $1, %ymm6, %xmm3
        vaddpd  %xmm6, %xmm3, %xmm3
        vhaddpd %xmm3, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm1     # %xmm1 = sum B[i][j]*x[j]

.Ltail:                                 # remaining n % 8 elements, scalar
        cmp     %r12, %r10
        jae     .Lfinish
        vmovsd  (%r10), %xmm2           # x[j]
        vmovsd  (%rsi), %xmm3           # A[i][j]
        vmulsd  %xmm2, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0
        vmovsd  (%rdx), %xmm4           # B[i][j]
        vmulsd  %xmm2, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm1, %xmm1
        add     $8, %r10
        add     $8, %rsi
        add     $8, %rdx
        jmp     .Ltail

.Lfinish:
        vmulsd  %xmm0, %xmm9, %xmm2     # alpha * dot(A row, x)
        vmulsd  %xmm1, %xmm10, %xmm3    # beta  * dot(B row, x)
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%r9)            # y[i]
        vmovsd  %xmm0, (%rcx)           # tmp[i] = dot(A row, x)

        add     $8, %rcx                # next tmp slot
        add     $8, %r9                 # next y slot
        dec     %rax
        jnz     .Lrow

        pop     %r12
        pop     %rbx
        ret

        .size   gesummv, .-gesummv
