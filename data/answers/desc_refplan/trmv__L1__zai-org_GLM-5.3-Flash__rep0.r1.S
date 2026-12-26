# void trmv(long n, const double *L, const double *x, double *y)
# y[i] = sum_{j=0..i} L[i][j] * x[j],  L row-major, lower triangle only.
# GNU assembler, AT&T syntax, System V x86-64. Uses AVX (256-bit), no FMA, no AVX-512.

    .text
    .globl trmv
    .type  trmv, @function
    .p2align 4
trmv:
    mov    %rdi, %rax            # rax = n (row-count limit)
    shl    $3, %rdi              # rdi = 8*n : byte stride between rows of L
    xor    %r8d, %r8d            # r8 = i = 0

.Lrow_loop:
    cmp    %rax, %r8
    jae    .Ldone                # i >= n -> finished

    # r11 = (i+1) & -4 : vector length for this row (largest multiple of 4 <= i+1)
    lea    1(%r8), %r10          # r10 = i + 1
    mov    %r10, %r11
    and    $-4, %r11

    vxorpd %ymm0, %ymm0, %ymm0   # accumulator = 0
    xor    %r9d, %r9d            # r9 = j = 0

.Lvec_loop:
    cmp    %r11, %r9
    jae    .Lreduce              # j >= (i+1)&-4 -> vector part done
    vmovupd (%rdx,%r9,8), %ymm1  # x[j..j+3]
    vmulpd  (%rsi,%r9,8), %ymm1, %ymm1   # L[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0  # accumulate
    add    $4, %r9
    jmp    .Lvec_loop

.Lreduce:
    # horizontal reduce of the 4 lanes of ymm0 into xmm0 lane 0
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [c, d]
    vaddpd   %xmm1, %xmm0, %xmm0    # xmm0 = [a+c, b+d]
    vhaddpd  %xmm0, %xmm0, %xmm0    # xmm0[0] = (b+d) + (a+c) = total
                                    # (vhaddpd already sums both pairs; do NOT
                                    #  add the low lane again)

.Lscal_loop:
    cmp    %r8, %r9
    ja     .Lstore               # j > i -> scalar tail done
    vmovsd (%rsi,%r9,8), %xmm1   # L[i][j]
    vmulsd (%rdx,%r9,8), %xmm1, %xmm1    # * x[j]
    vaddsd %xmm1, %xmm0, %xmm0
    inc    %r9
    jmp    .Lscal_loop

.Lstore:
    vmovsd %xmm0, (%rcx,%r8,8)   # y[i] = sum
    add    %rdi, %rsi            # advance row pointer by 8*n bytes
    inc    %r8
    jmp    .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size trmv, .-trmv
