# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# System V AMD64: m=rdi, n=rsi, A=rdx, x=rcx, y=r8, tmp=r9

    .text
    .globl atax

# Register usage (all caller-saved, no stack use):
#   rdi  row counter (counts down from m)
#   rsi  n (preserved throughout)
#   rdx  pointer to current row of A
#   rcx  x
#   r8   y
#   r9   pointer to tmp[i]
#   r10  column index j
#   r11  n & -4 (end of vectorized part)
#   rax  scratch for strides
#   ymm0 zero (for clearing y)
#   ymm1 per-row sum s / broadcast s
#   ymm2, ymm3 scratch

atax:
    # r11 = n rounded down to multiple of 4
    mov %rsi, %r11
    and $-4, %r11

    # ----- clear y: vector part, 4 doubles at a time -----
    vpxor %ymm0, %ymm0, %ymm0
    xor %r10, %r10
.Lclearv:
    cmp %r11, %r10
    jae .Lclears
    vmovups %ymm0, (%r8,%r10,8)
    add $4, %r10
    jmp .Lclearv
.Lclears:
    # ----- clear y: scalar part, tail columns -----
    cmp %rsi, %r10
    jae .Lcleardone
    vmovsd %xmm0, (%r8,%r10,8)
    inc %r10
    jmp .Lclears
.Lcleardone:

.Lrow:
    # ===== dot product s = sum_j A[i][j]*x[j] =====
    vxorpd %ymm1, %ymm1, %ymm1          # 4-lane partial-sum accumulator
    xor %r10, %r10
.Ldotv:
    cmp %r11, %r10
    jae .Ldothor
    vmovupd (%rdx,%r10,8), %ymm2        # A[i][j..j+3]
    vmovupd (%rcx,%r10,8), %ymm3        # x[j..j+3]
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    add $4, %r10
    jmp .Ldotv

.Ldothor:
    # add the four lanes into one scalar
    vextractf128 $1, %ymm1, %xmm2       # lanes 2,3
    vaddpd %xmm2, %xmm1, %xmm1          # low  = lane0+lane2, high = lane1+lane3
    vunpckhpd %xmm1, %xmm1, %xmm2       # xmm2 = high lane
    vaddsd %xmm2, %xmm1, %xmm1          # scalar sum

.Ldotsc:
    # scalar tail of the dot product
    cmp %rsi, %r10
    jae .Ldotdone
    vmulsd (%rdx,%r10,8), %xmm2, %xmm2  # A[i][j]*1 (reuse xmm2 as scratch)
    vmovsd (%rcx,%r10,8), %xmm3         # x[j]
    vmulsd %xmm3, %xmm2, %xmm2          # A[i][j]*x[j]
    vaddsd %xmm2, %xmm1, %xmm1
    inc %r10
    jmp .Ldotsc

.Ldotdone:
    vmovsd %xmm1, (%r9)                 # tmp[i] = s
    vbroadcastsd (%r9), %ymm1           # ymm lanes + xmm low lane = s

    # ===== y[j] += A[i][j] * s =====
    xor %r10, %r10
.LupdV:
    cmp %r11, %r10
    jae .LupdS
    vmovupd (%r8,%r10,8), %ymm2         # y[j..j+3]
    vmulpd (%rdx,%r10,8), %ymm1, %ymm3  # A[i][j..j+3] * s
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%r10,8)
    add $4, %r10
    jmp .LupdV

.LupdS:
    cmp %rsi, %r10
    jae .Lupddone
    vmulsd (%rdx,%r10,8), %xmm1, %xmm2  # A[i][j] * s
    vaddsd (%r8,%r10,8), %xmm2, %xmm2   # + y[j]
    vmovsd %xmm2, (%r8,%r10,8)          # y[j] = result
    inc %r10
    jmp .LupdS

.Lupddone:
    # advance row pointer by 8*n bytes
    mov %rsi, %rax
    shl $3, %rax
    add %rax, %rdx
    add $8, %r9                         # next tmp element
    dec %rdi
    jnz .Lrow

    vzeroupper
    ret
