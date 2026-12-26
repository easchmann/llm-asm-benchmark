# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# y = A^T (A x)
# GNU assembler, AT&T syntax, System V x86-64, AVX (256-bit, no FMA, no AVX-512)

    .text
    .globl  atax
    .type   atax, @function

# Register map (System V):
#   rdi = m (row counter)          rsi = n
#   rdx = A (row pointer)          rcx = x
#   r8  = y                        r9  = tmp (points at tmp[i])
#   r10 = column index j           r11 = n & ~3 (end of vector part)
#   ymm0 dot accumulator / scalar sum
#   ymm1, ymm3 temporaries; ymm4 broadcast of s; ymm5 zero (for clearing y)

atax:
    movq    %rsi, %r11
    andq    $-4, %r11               # r11 = n rounded down to multiple of 4

    vpxor   %ymm5, %ymm5, %ymm5     # zero register for clearing y

    # ---- Clear y: vector part (4 doubles at a time) ----
    xorl    %r10d, %r10d
.Lclr_v:
    cmpq    %r11, %r10
    jae     .Lclr_s
    vmovupd %ymm5, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lclr_v
.Lclr_s:
    # ---- Clear y: scalar tail ----
    movq    %r11, %r10
.Lclr_t:
    cmpq    %rsi, %r10
    jae     .Lclr_done
    vmovsd  %xmm5, (%r8,%r10,8)
    incq    %r10
    jmp     .Lclr_t
.Lclr_done:

.Lrow:
    # ---- tmp[i] = sum_j A[i][j]*x[j] : vector part ----
    vxorpd  %ymm0, %ymm0, %ymm0     # 4 partial sums
    xorl    %r10d, %r10d
.Ldot_v:
    cmpq    %r11, %r10
    jae     .Ldot_h
    vmovupd (%rdx,%r10,8), %ymm1    # A[i][j..j+3]
    vmovupd (%rcx,%r10,8), %ymm3    # x[j..j+3]
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r10
    jmp     .Ldot_v
.Ldot_h:
    # reduce 4 lanes to 1 scalar
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = lanes 2,3
    vaddpd  %xmm1, %xmm0, %xmm0     # lanes: (y0+y2, y1+y3)
    vhaddpd %xmm0, %xmm0, %xmm0     # low lane = total sum
.Ldot_t:
    # ---- scalar tail of the dot product ----
    cmpq    %rsi, %r10
    jae     .Ldot_done
    vmovsd  (%rdx,%r10,8), %xmm1    # A[i][j]
    vmovsd  (%rcx,%r10,8), %xmm3    # x[j]
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r10
    jmp     .Ldot_t
.Ldot_done:
    vmovsd  %xmm0, (%r9)            # tmp[i] = s
    vbroadcastsd (%r9), %ymm4       # ymm4 = s in all 4 lanes

    # ---- y[j] += A[i][j]*s : vector part ----
    xorl    %r10d, %r10d
.Ly_v:
    cmpq    %r11, %r10
    jae     .Ly_t
    vmovupd (%rdx,%r10,8), %ymm1    # A[i][j..j+3]
    vmulpd  %ymm4, %ymm1, %ymm1
    vmovupd (%r8,%r10,8), %ymm3     # y[j..j+3]
    vaddpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Ly_v
.Ly_t:
    # ---- scalar tail of the y update ----
    cmpq    %rsi, %r10
    jae     .Ly_done
    vmovsd  (%rdx,%r10,8), %xmm1    # A[i][j]
    vmulsd  %xmm4, %xmm1, %xmm1     # * s (low lane of ymm4 is s)
    vmovsd  (%r8,%r10,8), %xmm3     # y[j]
    vaddsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%r10,8)
    incq    %r10
    jmp     .Ly_t
.Ly_done:
    leaq    (%rdx,%rsi,8), %rdx     # advance A row pointer by 8*n
    addq    $8, %r9                 # advance tmp pointer by one double
    decq    %rdi
    jnz     .Lrow

    vzeroupper
    ret

    .size atax, . - atax
