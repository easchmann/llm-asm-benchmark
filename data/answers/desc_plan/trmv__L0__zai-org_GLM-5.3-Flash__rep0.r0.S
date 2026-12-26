# void trmv(long n, const double *L, const double *x, double *y)
# y[i] = sum_{j=0..i} L[i*n+j] * x[j]
# GNU as, AT&T syntax, System V x86-64, AVX (no AVX-512), no calls.

    .text
    .globl trmv
    .p2align 4

trmv:
    # RDI = n, RSI = L, RDX = x, RCX = y
    xorl    %r8d, %r8d              # i = 0 (row counter)

.Louter:
    leaq    1(%r8), %r9             # k = i+1 (elements in this row)

    # per-row setup
    vxorpd  %xmm0, %xmm0, %xmm0     # acc0 = 0 (zeroes full ymm0)
    vxorpd  %xmm1, %xmm1, %xmm1     # acc1 = 0 (zeroes full ymm1)
    xorl    %r10d, %r10d            # R10 = byte offset into row / x = 0
    movq    %r9, %r11
    shrq    $2, %r11                # R11 = number of 4-double vector blocks

.Lpair:
    cmpq    $2, %r11
    jb      .Lone
    # two blocks per iteration: alternating accumulators to hide latency
    vmovupd (%rsi,%r10), %ymm2      # L row, 4 doubles
    vmovupd (%rdx,%r10), %ymm3      # x, 4 doubles
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd 32(%rsi,%r10), %ymm2
    vmovupd 32(%rdx,%r10), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $64, %r10
    subq    $2, %r11
    jmp     .Lpair

.Lone:
    testq   %r11, %r11
    jz      .Ltail
    vmovupd (%rsi,%r10), %ymm2
    vmovupd (%rdx,%r10), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %r10

.Ltail:
    vaddpd  %ymm1, %ymm0, %ymm0     # combine the two accumulators

    # scalar tail: k & 3 elements (j = 4*(k>>2) .. i); never touches j > i
    movq    %r9, %r11
    andq    $3, %r11
.Lsloop:
    vmovsd  (%rsi,%r10), %xmm2
    vmulsd  (%rdx,%r10), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %r10
    decq    %r11
    jnz     .Lsloop

    # horizontal reduction: ymm0 = [l0 l1 | l2 l3]
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [l2 l3]
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = [l0+l2, l1+l3]
    vhaddpd %xmm0, %xmm0, %xmm0     # low lane = total sum
    vmovsd  %xmm0, (%rcx)           # y[i] = result

    # advance outer state
    incq    %r8                     # i++
    addq    $8, %rcx                # -> y[i+1]
    movq    %rdi, %rax
    shlq    $3, %rax                # n*8 bytes = row stride
    addq    %rax, %rsi              # -> L[(i+1)][0]
    cmpq    %rdi, %r8
    jb      .Louter

    vzeroupper
    ret
