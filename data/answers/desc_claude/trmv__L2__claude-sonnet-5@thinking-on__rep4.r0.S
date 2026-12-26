# void trmv(long n, const double *L, const double *x, double *y)
# y = L * x, L lower triangular (including diagonal), row-major n x n
#
# Arguments (SysV AMD64):
#   rdi = n
#   rsi = L
#   rdx = x
#   rcx = y
#
# For each row i (0 <= i < n):
#   y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]

    .text
    .globl trmv
    .type trmv,@function
trmv:
    testq   %rdi, %rdi
    jle     .Lret

    leaq    (,%rdi,8), %r9        # r9 = n*8 (row stride in bytes)
    xorq    %r8, %r8              # r8 = i = 0
    # %rsi currently holds L; it will be used as the running row pointer.

.Lrow_loop:
    cmpq    %rdi, %r8
    jge     .Lret

    leaq    8(,%r8,8), %r11       # r11 = (i+1)*8 = len_bytes for this row
    xorq    %r10, %r10            # r10 = j_offset (bytes) = 0
    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator = 0

.Lvec_loop:
    leaq    32(%r10), %rax
    cmpq    %r11, %rax
    jg      .Lvec_done
    vmovupd (%rsi,%r10), %ymm1
    vmovupd (%rdx,%r10), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    movq    %rax, %r10
    jmp     .Lvec_loop

.Lvec_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0    # xmm0 = low2 + high2
    vhaddpd %xmm0, %xmm0, %xmm0    # xmm0[0] = sum of both lanes

.Lscalar_loop:
    cmpq    %r11, %r10
    jge     .Lscalar_done
    vmovsd  (%rsi,%r10), %xmm1
    vmovsd  (%rdx,%r10), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %r10
    jmp     .Lscalar_loop

.Lscalar_done:
    vmovsd  %xmm0, (%rcx,%r8,8)

    addq    %r9, %rsi             # advance row pointer to next row
    incq    %r8
    jmp     .Lrow_loop

.Lret:
    vzeroupper
    ret
    .size trmv, .-trmv
