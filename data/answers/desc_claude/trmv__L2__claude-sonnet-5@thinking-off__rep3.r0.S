.text
.globl trmv
.type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r8, %r8          # r8 = i, row index

.Lrow_loop:
    cmpq    %rdi, %r8
    jge     .Ldone

    # compute y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]
    # row pointer = L + i*n  (in r9)
    movq    %r8, %r9
    imulq   %rdi, %r9
    leaq    (%rsi,%r9,8), %r9   # r9 = &L[i*n]

    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator vector
    xorq    %rax, %rax          # j = 0
    movq    %r8, %r10
    addq    $1, %r10            # count = i+1 elements to sum

    movq    %r10, %r11
    andq    $-4, %r11           # r11 = count rounded down to multiple of 4

.Lvec_loop:
    cmpq    %r11, %rax
    jge     .Lvec_tail
    vmovupd (%r9,%rax,8), %ymm1      # load L row chunk
    vmovupd (%rdx,%rax,8), %ymm2     # load x chunk
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq    $4, %rax
    jmp     .Lvec_loop

.Lvec_tail:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0      # xmm0 low = scalar sum of vector part

.Lscalar_loop:
    cmpq    %r10, %rax
    jge     .Lstore
    vmovsd  (%r9,%rax,8), %xmm1
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Lscalar_loop

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)

    incq    %r8
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret

.size trmv, .-trmv
