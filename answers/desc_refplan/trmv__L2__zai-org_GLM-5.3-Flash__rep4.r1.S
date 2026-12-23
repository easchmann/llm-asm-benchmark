# void trmv(long n, const double *L, const double *x, double *y)
# y = L x, L lower triangular n x n, row-major, entries above diagonal ignored.
# GNU assembler, AT&T syntax, System V AMD64.

    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    # rax = 8*n (row stride), r8 = i, r9 = j, r10 = i+1, r11 = (i+1) & ~3
    leaq    0(,%rdi,8), %rax        # rax = 8*n
    xorl    %r8d, %r8d              # i = 0

.Lrow_loop:
    cmpq    %rdi, %r8
    jge     .Ldone

    leaq    1(%r8), %r10            # r10 = i + 1
    movq    %r10, %r11
    andq    $-4, %r11               # r11 = (i+1) & ~3, vector part bound

    vpxor   %xmm0, %xmm0, %xmm0     # accumulator = 0 (all 256 bits)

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
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r9
    jmp     .Lscal_loop

    # ---- horizontal sum of the 4 accumulator lanes ----
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1   # high 2 lanes
    vaddpd  %xmm1, %xmm0, %xmm0     # {a0+a2, a1+a3}
    vhaddpd %xmm0, %xmm0, %xmm0     # low half = full sum
    vmovsd  %xmm0, (%rcx,%r8,8)     # y[i] = sum

    addq    %rax, %rsi              # advance to next row of L
    incq    %r8
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size   trmv, .-trmv
