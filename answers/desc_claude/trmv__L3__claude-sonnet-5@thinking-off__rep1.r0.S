# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
#
# For each row i (0 <= i < n):
#   y[i] = sum_{j=0..i} L[i*n+j] * x[j]
#
# Inner loop processes j in [0, i] inclusive using AVX2 (4 doubles) then scalar tail.

.globl trmv
.type trmv, @function

trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r8, %r8          # r8 = i, current row index

.Lrow_loop:
    cmpq    %rdi, %r8
    jge     .Ldone

    # row pointer: L + i*n  (in elements)
    movq    %r8, %r9
    imulq   %rdi, %r9         # r9 = i*n
    leaq    (%rsi,%r9,8), %r10   # r10 = &L[i*n]  (row base)

    # number of elements to sum = i+1
    leaq    1(%r8), %r11      # r11 = i+1  (count)

    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator vector
    xorq    %rax, %rax        # j = 0

    movq    %r11, %r9
    andq    $-4, %r9          # r9 = count rounded down to multiple of 4

.Lvec_loop:
    cmpq    %r9, %rax
    jge     .Lvec_done

    vmovupd (%r10,%rax,8), %ymm1      # L row chunk
    vmovupd (%rdx,%rax,8), %ymm2      # x chunk
    vfmadd231pd %ymm2, %ymm1, %ymm0   # ymm0 += ymm1*ymm2

    addq    $4, %rax
    jmp     .Lvec_loop

.Lvec_done:
    # horizontal sum of ymm0 into xmm_sum (scalar double)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0       # xmm0 = low128 + high128 (2 doubles)
    vhaddpd %xmm0, %xmm0, %xmm0       # sum both into [0]

    # scalar tail: j from rax to count-1
.Lscalar_loop:
    cmpq    %r11, %rax
    jge     .Lscalar_done

    vmovsd  (%r10,%rax,8), %xmm2
    vmovsd  (%rdx,%rax,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %rax
    jmp     .Lscalar_loop

.Lscalar_done:
    vmovsd  %xmm0, (%rcx,%r8,8)

    incq    %r8
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret

.size trmv, .-trmv
