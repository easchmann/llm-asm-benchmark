# void trmv(long n, const double *L, const double *x, double *y)
# y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]   (L row-major, only lower triangle used)
# GNU assembler, AT&T syntax, x86-64 System V, AVX.

    .text
    .globl trmv
    .type trmv, @function
trmv:
    # SysV args: rdi = n, rsi = L, rdx = x, rcx = y
    # Only caller-saved registers are used: rdi rsi rdx rcx r8 r9 r10 + xmm/ymm.
    xorl   %r8d, %r8d              # i = 0

.Louter_loop:
    cmpq   %rdi, %r8               # i >= n ?
    jge    .Ldone

    leaq   1(%r8), %r10            # r10 = count = i + 1 elements to process
    xorl   %r9d, %r9d              # r9  = j (element index within row)
    vxorpd %ymm0, %ymm0, %ymm0     # accumulator A (lanes 0..3)
    vxorpd %ymm1, %ymm1, %ymm1     # accumulator B (independent, lanes 0..3)

    # main loop: 8 doubles per iteration
.Lvec8:
    cmpq   $8, %r10
    jl     .Lvec4
    vmovupd (%rsi,%r9,8), %ymm2           # L row elements j..j+3
    vmulpd  (%rdx,%r9,8), %ymm2, %ymm2    # * x[j..j+3]
    vmovupd 32(%rsi,%r9,8), %ymm3         # L row elements j+4..j+7
    vmulpd  32(%rdx,%r9,8), %ymm3, %ymm3  # * x[j+4..j+7]
    vaddpd  %ymm2, %ymm0, %ymm0           # fold into accumulator A
    vaddpd  %ymm3, %ymm1, %ymm1           # fold into accumulator B
    addq    $8, %r9
    subq    $8, %r10
    jmp     .Lvec8

    # 4 doubles per iteration
.Lvec4:
    cmpq   $4, %r10
    jl     .Lscalar_tail
    vmovupd (%rsi,%r9,8), %ymm2
    vmulpd  (%rdx,%r9,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %r9
    subq    $4, %r10
    jmp     .Lvec4

    # scalar tail: 0..3 remaining elements, accumulate on lane 0 of ymm1
.Lscalar_tail:
    testq  %r10, %r10
    jle    .Lstore
    vmovsd (%rsi,%r9,8), %xmm0
    vmulsd (%rdx,%r9,8), %xmm0, %xmm0
    vaddsd %xmm0, %xmm1, %xmm1
    incq   %r9
    decq   %r10
    jmp    .Lscalar_tail

.Lstore:
    # horizontal sum of all 8 lanes of (ymm0 + ymm1)
    vaddpd        %ymm1, %ymm0, %ymm0
    vextractf128  $1, %ymm0, %xmm1      # xmm1 = [s2, s3]
    vaddpd        %xmm1, %xmm0, %xmm0   # xmm0 = [s0+s2, s1+s3]
    vunpckhpd     %xmm0, %xmm0, %xmm1   # xmm1 = [s1+s3, s1+s3]
    vaddsd        %xmm1, %xmm0, %xmm0   # xmm0 = (s0+s2)+(s1+s3)  (+ scalar tail)
    vmovsd %xmm0, (%rcx)                # y[i] = result

    # advance row pointer by n doubles, y pointer by 1 double, i by 1
    leaq   (%rsi,%rdi,8), %rsi
    addq   $8, %rcx
    incq   %r8
    jmp    .Louter_loop

.Ldone:
    vzeroupper
    ret
    .size trmv, .-trmv
