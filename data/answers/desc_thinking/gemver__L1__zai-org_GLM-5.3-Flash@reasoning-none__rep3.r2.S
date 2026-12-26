# ---------------------------------------------------------------------------
# gemver — x86-64 System V ABI, GNU assembler, AT&T syntax, Linux.
#
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
#   for i,j:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
#   for i:    x[i]    += beta * (sum over j of A[j][i]*y[j])
#   for i:    x[i]    += z[i]
#   for i:    w[i]    += alpha * (sum over j of A[i][j]*x[j])
#
# A is n x n row-major: A[i][j] at A + (i*n + j)*8.  n >= 1 at runtime.
#
# Args:  xmm0=alpha, xmm1=beta, rdi=n, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2,
#        stack: w, x, y, z.
#
# 256-bit AVX vhaddpd works as two independent 128-bit horizontal adds and
# never mixes the two 128-bit lanes, so it cannot by itself collapse all
# four accumulator lanes.  The phase-4 reduction therefore lowers the YMM
# accumulator with vextractf128 and finishes with 128-bit ops.
# ---------------------------------------------------------------------------

    .text
    .p2align 4
    .globl gemver
    .type  gemver, @function

gemver:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $16, %rsp               # small frame: [%rsp] holds beta

    movq  72(%rsp), %r15          # w
    movq  80(%rsp), %r10          # x
    movq  88(%rsp), %r11          # y
    movq  %rdi, %r12              # n
    movq  %rsi, %r13              # A
    movq  %rdx, %r14              # u1
    movq  %rcx, %rbx              # v1
    movq  %r8,  %rbp              # u2          (%r9 already holds v2)
    vmovapd %xmm0, %xmm15         # alpha  (needed in phase 4)
    vmovsd  %xmm1, (%rsp)         # beta   (needed in phase 2)
    movq  %r12, %rdi
    shlq  $3, %rdi                # %rdi = 8*n : row stride of A

# ===================== phase 1 =====================
# A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    movq  %r13, %rsi              # %rsi = &A[i][0]
    xorl  %eax, %eax              # i = 0
.Lp1_i:
    cmpq  %r12, %rax
    jae   .Lp1_done
    vbroadcastsd (%r14,%rax,8), %ymm0    # u1[i] in all lanes
    vbroadcastsd (%rbp,%rax,8), %ymm1    # u2[i] in all lanes
    movq  %r12, %r8
    andq  $-4, %r8                # vector part covers n & ~3 elements
    xorl  %ecx, %ecx              # j = 0
.Lp1_j:
    cmpq  %r8, %rcx
    jae   .Lp1_stail
    vmovupd (%rsi,%rcx,8), %ymm2         # A[i][j..j+3]
    vmulpd  (%rbx,%rcx,8), %ymm0, %ymm3  # u1[i]*v1[j..j+3]
    vmulpd  (%r9,%rcx,8),  %ymm1, %ymm4  # u2[i]*v2[j..j+3]
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rcx,8)
    addq  $4, %rcx
    jmp   .Lp1_j
.Lp1_stail:
    cmpq  %r12, %rcx
    jae   .Lp1_inext
.Lp1_sj:
    vmovsd (%rsi,%rcx,8), %xmm2          # A[i][j]
    vmulsd (%rbx,%rcx,8), %xmm0, %xmm3   # u1[i]*v1[j]
    vmulsd (%r9,%rcx,8),  %xmm1, %xmm4   # u2[i]*v2[j]
    vaddsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm4, %xmm2, %xmm2
    vmovsd %xmm2, (%rsi,%rcx,8)
    incq  %rcx
    cmpq  %r12, %rcx
    jb    .Lp1_sj
.Lp1_inext:
    addq  %rdi, %rsi              # next row
    incq  %rax
    jmp   .Lp1_i
.Lp1_done:

# ===================== phase 2 =====================
# x[i] += beta * sum_j A[j][i]*y[j]; process 4 columns per block:
# walk down all rows accumulating the block's 4 column sums, then
# multiply the sums by beta once and add them to x.
    vbroadcastsd (%rsp), %ymm14   # beta in all lanes
    movq  %r12, %r8
    andq  $-4, %r8                # vector range of columns
    xorl  %eax, %eax              # first column of the block
.Lp2_block:
    cmpq  %r8, %rax
    jae   .Lp2_tail
    movq  %r13, %rsi              # %rsi = &A[j][col]
    vxorpd %ymm1, %ymm1, %ymm1    # 4 accumulators, one per column
    xorl  %ecx, %ecx              # j = 0
.Lp2_j:
    cmpq  %r12, %rcx
    jae   .Lp2_store
    vbroadcastsd (%r11,%rcx,8), %ymm0    # y[j] in all lanes
    vmulpd  (%rsi,%rax,8), %ymm0, %ymm0  # A[j][col..col+3] * y[j]
    vaddpd  %ymm0, %ymm1, %ymm1
    addq  %rdi, %rsi              # next row
    incq  %rcx
    jmp   .Lp2_j
.Lp2_store:
    vmulpd  %ymm14, %ymm1, %ymm1         # sums * beta
    vaddpd  (%r10,%rax,8), %ymm1, %ymm1  # x[col..col+3] +=
    vmovupd %ymm1, (%r10,%rax,8)
    addq  $4, %rax                       # next column block
    jmp   .Lp2_block
.Lp2_tail:
    cmpq  %r12, %rax
    jae   .Lp2_done
    movq  %r13, %rsi              # remaining columns: same math, scalar
    vxorpd %xmm1, %xmm1, %xmm1
    xorl  %ecx, %ecx
.Lp2_sj:
    cmpq  %r12, %rcx
    jae   .Lp2_snext
    vmovsd (%r11,%rcx,8), %xmm0          # y[j]
    vmulsd (%rsi,%rax,8), %xmm0, %xmm0   # y[j]*A[j][i]
    vaddsd %xmm0, %xmm1, %xmm1
    addq  %rdi, %rsi              # next row
    incq  %rcx
    jmp   .Lp2_sj
.Lp2_snext:
    vmulsd %xmm14, %xmm1, %xmm1          # * beta
    vaddsd (%r10,%rax,8), %xmm1, %xmm1   # x[i] +=
    vmovsd %xmm1, (%r10,%rax,8)
    incq  %rax
    cmpq  %r12, %rax
    jb    .Lp2_tail
.Lp2_done:

# ===================== phase 3 =====================
# x[i] += z[i]
    movq  96(%rsp), %r11          # z
    movq  %r12, %r8
    andq  $-4, %r8
    xorl  %ecx, %ecx
.Lp3_v:
    cmpq  %r8, %rcx
    jae   .Lp3_tail
    vmovupd (%r10,%rcx,8), %ymm0
    vaddpd  (%r11,%rcx,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rcx,8)
    addq  $4, %rcx
    jmp   .Lp3_v
.Lp3_tail:
    cmpq  %r12, %rcx
    jae   .Lp3_done
.Lp3_s:
    vmovsd (%r10,%rcx,8), %xmm0
    vaddsd (%r11,%rcx,8), %xmm0, %xmm0
    vmovsd %xmm0, (%r10,%rcx,8)
    incq  %rcx
    cmpq  %r12, %rcx
    jb    .Lp3_s
.Lp3_done:

# ===================== phase 4 =====================
# w[i] += alpha * (sum over j of A[i][j]*x[j])
    movq  %r13, %rsi              # %rsi = &A[i][0]
    movq  %r12, %r9
    andq  $-4, %r9                # vector limit, fixed for every row
    xorl  %eax, %eax              # i = 0
.Lp4_i:
    cmpq  %r12, %rax
    jae   .Lp4_done
    vxorpd %ymm1, %ymm1, %ymm1    # 4-lane dot accumulator d0..d3
    xorl  %ecx, %ecx              # j = 0
.Lp4_j:
    cmpq  %r9, %rcx
    jae   .Lp4_stail
    vmovupd (%rsi,%rcx,8), %ymm0         # A[i][j..j+3]
    vmulpd  (%r10,%rcx,8), %ymm0, %ymm0  # * x[j..j+3]
    vaddpd  %ymm0, %ymm1, %ymm1
    addq  $4, %rcx
    jmp   .Lp4_j
.Lp4_stail:
    vxorpd %xmm2, %xmm2, %xmm2    # scalar remainder accumulator (0 if none)
    cmpq  %r12, %rcx
    jae   .Lp4_reduce
.Lp4_sj:
    vmovsd (%rsi,%rcx,8), %xmm0          # A[i][j]
    vmulsd (%r10,%rcx,8), %xmm0, %xmm3   # * x[j]
    vaddsd %xmm3, %xmm2, %xmm2
    incq  %rcx
    cmpq  %r12, %rcx
    jb    .Lp4_sj
.Lp4_reduce:
    # d = (d0, d1, d2, d3).  256-bit vhaddpd operates on two independent
    # 128-bit lanes, so use vextractf128 and finish with 128-bit ops:
    vextractf128 $1, %ymm1, %xmm3        # (d2, d3)
    vaddpd   %xmm3, %xmm1, %xmm3         # (d0+d2, d1+d3)
    vhaddpd  %xmm3, %xmm3, %xmm3         # [0] = (d0+d2)+(d1+d3) = full sum
    vaddsd   %xmm2, %xmm3, %xmm3         # add remainder products
    vmovsd (%r15,%rax,8), %xmm0          # w[i]
    vmulsd %xmm3, %xmm15, %xmm4          # alpha * dot
    vaddsd %xmm4, %xmm0, %xmm0           # w[i] +=
    vmovsd %xmm0, (%r15,%rax,8)
    addq  %rdi, %rsi              # next row
    incq  %rax
    jmp   .Lp4_i
.Lp4_done:

# --- epilogue ---
    vzeroupper
    addq  $16, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret

    .size gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
