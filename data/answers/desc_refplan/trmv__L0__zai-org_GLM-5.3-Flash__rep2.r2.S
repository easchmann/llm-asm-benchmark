# void trmv(long n, const double *L, const double *x, double *y)
# Computes y[i] = sum_{j=0..i} L[i*n+j] * x[j]  (lower triangle of row-major L)

    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    # %rdi = n, %rsi = L, %rdx = x, %rcx = y
    movq    %rdi, %rax
    shlq    $3, %rax                 # %rax = 8 * n (row stride in bytes)
    xorl    %r8d, %r8d               # i = 0

.Lrow:
    vxorps  %ymm0, %ymm0, %ymm0      # clear accumulator (4 partial-sum lanes)
    leaq    1(%r8), %r10             # r10 = i + 1 (entries of row i to use)
    movq    %r10, %r11
    andq    $-4, %r11                # r11 = largest multiple of 4 <= i+1
    xorl    %r9d, %r9d               # j = 0

    # --- vector part: j runs 0 .. r11-1 in steps of 4 ---
.Lvec:
    cmpq    %r11, %r9
    jae     .Lvec_done
    vmovupd (%rdx,%r9,8), %ymm1      # x[j..j+3]
    vmulpd  (%rsi,%r9,8), %ymm1, %ymm1   # L[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    jmp     .Lvec
.Lvec_done:

    # --- horizontal reduce: 4 lanes -> scalar sum in low 64 bits of xmm2 ---
    vextractf128 $0x1, %ymm0, %xmm2  # xmm2 = [s2, s3]
    vaddpd  %xmm0, %xmm2, %xmm2      # xmm2 = [s0+s2, s1+s3]
    vhaddpd %xmm2, %xmm2, %xmm2      # low lane = (s0+s2) + (s1+s3)

    # --- scalar tail: j runs r11 .. i (at most 3 iterations) ---
.Lscal:
    cmpq    %r10, %r9
    jae     .Lscal_done
    vmovsd  (%rdx,%r9,8), %xmm1      # xmm1 = x[j]
    vmulsd  (%rsi,%r9,8), %xmm1, %xmm1   # xmm1 = L[i][j] * x[j]
    vaddsd  %xmm1, %xmm2, %xmm2      # sum += xmm1
    incq    %r9
    jmp     .Lscal
.Lscal_done:

    # --- store y[i] and advance to the next row of L ---
    vmovsd  %xmm2, (%rcx,%r8,8)
    addq    %rax, %rsi               # row pointer += 8*n
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Lrow

    vzeroupper
    ret
    .size   trmv, .-trmv
