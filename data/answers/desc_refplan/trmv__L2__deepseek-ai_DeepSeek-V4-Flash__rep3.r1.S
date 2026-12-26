.globl trmv
.text

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
trmv:
    xorl    %r8d, %r8d              # i = 0

row_loop:
    cmpq    %rdi, %r8
    jge     .done

    leaq    1(%r8), %r10            # r10 = i+1
    movq    %r10, %r11
    andq    $-4, %r11               # r11 = (i+1) & -4

    vxorpd  %ymm0, %ymm0, %ymm0    # sum = 0

    xorl    %r9d, %r9d              # j = 0
    testq   %r11, %r11
    je      .scalar_start

vec_loop:
    vmovupd (%rsi,%r9,8), %ymm1     # load 4 L values
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    cmpq    %r11, %r9
    jl      vec_loop

    # Horizontal reduce ymm0 to scalar in xmm0
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    movhlps %xmm0, %xmm1            # high 64 bits of low half
    addsd   %xmm1, %xmm0            # sum total in low double of xmm0

.scalar_start:
    cmpq    %r8, %r11
    jg      .store_result           # if r11 > i, no scalars

scalar_loop:
    movsd   (%rsi,%r9,8), %xmm1
    mulsd   (%rdx,%r9,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %r9
    cmpq    %r8, %r9
    jle     scalar_loop

.store_result:
    movsd   %xmm0, (%rcx,%r8,8)

    leaq    (%rsi,%rdi,8), %rsi
    incq    %r8
    jmp     row_loop

.done:
    vzeroupper
    ret
