# void trmv(long n, const double *L, const double *x, double *y)
# y = L x, L lower triangular n x n, row-major, entries above diagonal ignored.
# GNU assembler, AT&T syntax, System V AMD64.
#
# Previous bug: AVX-128 scalar instructions (vaddsd, vhaddpd, ...) zero the
# upper 128 bits of the destination YMM, destroying accumulated lanes 2 and 3
# of the vector accumulator. Fixed by keeping the scalar tail sum in its own
# xmm register (xmm2) and folding it in after the horizontal reduction.

    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    # rax = 8*n (row stride), r8 = i, r9 = j, r10 = i+1, r11 = (i+1) & ~3
    # ymm0 = vector accumulator, xmm2 = scalar tail accumulator
    leaq    0(,%rdi,8), %rax        # rax = 8*n
    xorl    %r8d, %r8d              # i = 0

.Lrow_loop:
    cmpq    %rdi, %r8
    jge     .Ldone

    leaq    1(%r8), %r10            # r10 = i + 1
    movq    %r10, %r11
    andq    $-4, %r11               # r11 = (i+1) & ~3, vector part bound

    vpxor   %xmm0, %xmm0, %xmm0     # vector accumulator = 0 (all 256 bits)
    vpxor   %xmm2, %xmm2, %xmm2     # scalar tail accumulator = 0

    # ---- vector part: j in [0, r11), 4 doubles at a time ----
    xorl    %r9d, %r9d              # j = 0
.Lvec_loop:
    cmpq    %r11, %r9
    jge     .Ltail
    vmovupd (%rsi,%r9,8), %ymm1     # L[i][j..j+3]
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1   # * x[j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    jmp     .Lvec_loop

    # ---- scalar part: j in [r11, i] ----
.Ltail:
    movq    %r11, %r9
.Lscal_loop:
    cmpq    %r8, %r9
    jg      .Lreduce
    vmovsd  (%rsi,%r9,8), %xmm1     # L[i][j]
    vmulsd  (%rdx,%r9,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2     # accumulate in xmm2, ymm0 untouched
    incq    %r9
    jmp     .Lscal_loop

    # ---- horizontal sum of the 4 accumulator lanes + scalar tail ----
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1   # high 2 lanes -> {a2, a3}
    vaddpd  %xmm1, %xmm0, %xmm0     # {a0+a2, a1+a3}
    vhaddpd %xmm0, %xmm0, %xmm0     # low half = a0+a1+a2+a3
    vaddsd  %xmm2, %xmm0, %xmm0     # + scalar tail
    vmovsd  %xmm0, (%rcx,%r8,8)     # y[i] = sum

    addq    %rax, %rsi              # advance to next row of L
    incq    %r8
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size   trmv, .-trmv
