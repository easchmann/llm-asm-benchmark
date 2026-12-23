# atax: y = A' * (A * x), computed row by row using tmp as scratch.
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# System V AMD64: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp

    .text
    .globl atax
    .type atax, @function
atax:
    # r11 = n & -4  (end of the 4-lane vector part)
    movq %rsi, %r11
    andq $-4, %r11

    # rax = 8*n = row stride of A in bytes
    movq %rsi, %rax
    shlq $3, %rax

    # ymm0 = 0, used to clear y (its initial contents are undefined)
    vxorpd %ymm0, %ymm0, %ymm0

    # ---- clear y, vector part: 4 doubles at a time ----
    xorl %r10d, %r10d
.Lclear_vec:
    cmpq %r11, %r10
    jae .Lclear_scalar
    vmovupd %ymm0, (%r8,%r10,8)
    addq $4, %r10
    jmp .Lclear_vec
.Lclear_scalar:
    # ---- clear y, scalar tail ----
    cmpq %rsi, %r10
    jae .Lrow
    vmovsd %xmm0, (%r8,%r10,8)
    incq %r10
    jmp .Lclear_scalar

    # ================= row loop =================
.Lrow:
    # --- tmp[i] = dot(A[i], x) ---
    vxorpd %ymm1, %ymm1, %ymm1          # 4 partial sums
    xorl %r10d, %r10d
.Ldot_vec:
    cmpq %r11, %r10
    jae .Ldot_reduce
    vmovupd (%rdx,%r10,8), %ymm2        # A[i][j..j+3]
    vmovupd (%rcx,%r10,8), %ymm3        # x[j..j+3]
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    addq $4, %r10
    jmp .Ldot_vec
.Ldot_reduce:
    # fold the 4 lanes into one scalar sum:
    # after vaddpd: lane0 = p0+p2, lane1 = p1+p3
    # a single vhaddpd then yields lane0 = lane1 + lane0 = total
    vextractf128 $0x1, %ymm1, %xmm2     # upper two lanes
    vaddpd  %xmm2, %xmm1, %xmm1         # [p0+p2, p1+p3]
    vhaddpd %xmm1, %xmm1, %xmm1         # low lane = (p1+p3)+(p0+p2)
.Ldot_scalar:
    cmpq %rsi, %r10
    jae .Ldot_done
    vmovsd (%rdx,%r10,8), %xmm2         # A[i][j]
    vmovsd (%rcx,%r10,8), %xmm3         # x[j]
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    incq %r10
    jmp .Ldot_scalar
.Ldot_done:
    vmovsd %xmm1, (%r9)                 # tmp[i] = s
    vbroadcastsd (%r9), %ymm1           # all four lanes = s

    # --- y[j] += A[i][j] * tmp[i] ---
    xorl %r10d, %r10d
.Ly_vec:
    cmpq %r11, %r10
    jae .Ly_scalar
    vmovupd (%rdx,%r10,8), %ymm2        # A[i][j..j+3]
    vmulpd %ymm1, %ymm2, %ymm2          # A[i][j..j+3] * s
    vmovupd (%r8,%r10,8), %ymm3         # y[j..j+3]
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%r10,8)
    addq $4, %r10
    jmp .Ly_vec
.Ly_scalar:
    cmpq %rsi, %r10
    jae .Ly_done
    vmovsd (%rdx,%r10,8), %xmm2         # A[i][j]
    vmulsd %xmm1, %xmm2, %xmm2          # * s
    vmovsd (%r8,%r10,8), %xmm3          # y[j]
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%r8,%r10,8)
    incq %r10
    jmp .Ly_scalar
.Ly_done:
    # advance to next row: A row pointer += 8*n, tmp pointer += 8
    addq %rax, %rdx
    addq $8, %r9
    decq %rdi                           # m >= 1 guaranteed
    jnz .Lrow

    vzeroupper
    ret
    .size atax, .-atax
