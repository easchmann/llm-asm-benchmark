# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# System V AMD64: m=rdi, n=rsi, A=rdx, x=rcx, y=r8, tmp=r9
# GNU assembler, AT&T syntax. AVX (256-bit) only, no FMA.

        .text
        .globl atax
        .type  atax, @function
atax:
# Register usage (all caller-saved, nothing saved on the stack):
#   rdi : row counter (counts down from m)
#   rsi : n (constant)
#   rdx : pointer to current row of A, advances by 8*n per row
#   rcx : x (constant)
#   r8  : y (constant)
#   r9  : pointer to tmp[i], advances by 8 per row
#   r10 : column index j
#   r11 : n & -4, end of the 4-wide vector part
#   rax : scratch (row stride)
#   ymm0: accumulator / broadcast s

        # r11 = n rounded down to a multiple of 4
        movq    %rsi, %r11
        andq    $-4, %r11

# ---- 1. Clear y (initial contents undefined) ----
        vxorpd  %ymm0, %ymm0, %ymm0
        xorl    %r10d, %r10d
.Lclear_vec:
        cmpq    %r11, %r10
        jae     .Lclear_scalar
        vmovupd %ymm0, (%r8,%r10,8)         # zero y[j..j+3]
        addq    $4, %r10
        jmp     .Lclear_vec
.Lclear_scalar:
        cmpq    %rsi, %r10
        jae     .Lclear_done
        vmovsd  %xmm0, (%r8,%r10,8)         # zero y[j]
        incq    %r10
        jmp     .Lclear_scalar
.Lclear_done:

# ---- 2. Main loop over rows ----
.Lrow:
        # ---- 2a. dot product: s = sum_j A[i][j] * x[j] ----
        vxorpd  %ymm0, %ymm0, %ymm0         # 4 lane partial sums
        xorl    %r10d, %r10d
.Ldot_vec:
        cmpq    %r11, %r10
        jae     .Ldot_reduce
        vmovupd (%rdx,%r10,8), %ymm1        # A[i][j..j+3]
        vmovupd (%rcx,%r10,8), %ymm2        # x[j..j+3]
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $4, %r10
        jmp     .Ldot_vec
.Ldot_reduce:
        # fold the four lanes into one scalar
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0         # lanes: s0+s2, s1+s3
        vunpckhpd %xmm0, %xmm0, %xmm1       # broadcast high lane
        vaddsd  %xmm1, %xmm0, %xmm0         # full sum
.Ldot_scalar:
        cmpq    %rsi, %r10
        jae     .Ldot_store
        vmovsd  (%rdx,%r10,8), %xmm1        # A[i][j]
        vmulsd  (%rcx,%r10,8), %xmm1, %xmm1 # * x[j]
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %r10
        jmp     .Ldot_scalar
.Ldot_store:
        vmovsd  %xmm0, (%r9)                # tmp[i] = s

        # ---- 2c. y[j] += A[i][j] * tmp[i] ----
        xorl    %r10d, %r10d
        vbroadcastsd (%r9), %ymm2           # broadcast tmp[i] (m64 -> ymm)
.Ly_vec:
        cmpq    %r11, %r10
        jae     .Ly_scalar
        vmovupd (%r8,%r10,8), %ymm3         # y[j..j+3]
        vmovupd (%rdx,%r10,8), %ymm4        # A[i][j..j+3]
        vmulpd  %ymm2, %ymm4, %ymm4         # A[i][j..j+3] * s
        vaddpd  %ymm4, %ymm3, %ymm3
        vmovupd %ymm3, (%r8,%r10,8)
        addq    $4, %r10
        jmp     .Ly_vec
.Ly_scalar:
        cmpq    %rsi, %r10
        jae     .Ly_done
        vmovsd  (%r8,%r10,8), %xmm3         # y[j]
        vmulsd  (%rdx,%r10,8), %xmm2, %xmm4 # A[i][j] * s
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  %xmm3, (%r8,%r10,8)
        incq    %r10
        jmp     .Ly_scalar
.Ly_done:

        # ---- 2d. advance row pointer, tmp pointer, row counter ----
        movq    %rsi, %rax
        shlq    $3, %rax                    # 8*n
        addq    %rax, %rdx
        addq    $8, %r9
        decq    %rdi
        jnz     .Lrow

        vzeroupper
        ret
        .size  atax, .-atax
