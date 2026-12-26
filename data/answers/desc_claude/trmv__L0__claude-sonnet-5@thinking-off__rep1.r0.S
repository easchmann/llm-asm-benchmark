# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y

.globl trmv
.type trmv,@function

trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r8, %r8        # i = 0

.Lrow_loop:
    # compute y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]
    movq    %r8, %r9         # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator vector

    leaq    (%r8,%r8,0), %r10  # dummy, will recompute row base below
    # row base pointer = L + i*n
    movq    %r8, %r10
    imulq   %rdi, %r10
    leaq    (%rsi,%r10,8), %r11   # r11 = &L[i*n]

    xorq    %r9, %r9         # j = 0
    movq    %r8, %r12        # count = i+1
    incq    %r12

    movq    %r12, %r13
    andq    $-4, %r13        # r13 = count rounded down to multiple of 4

.Lvec_loop:
    cmpq    %r13, %r9
    jge     .Ltail_setup

    vmovupd (%r11,%r9,8), %ymm1      # L[i*n + j .. j+3]
    vmovupd (%rdx,%r9,8), %ymm2      # x[j .. j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq    $4, %r9
    jmp     .Lvec_loop

.Ltail_setup:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0      # scalar sum in low of xmm0

.Ltail_loop:
    cmpq    %r12, %r9
    jge     .Lstore
    vmovsd  (%r11,%r9,8), %xmm1
    vmovsd  (%rdx,%r9,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r9
    jmp     .Ltail_loop

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)

    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lrow_loop

.Ldone:
    vzeroupper
    ret
