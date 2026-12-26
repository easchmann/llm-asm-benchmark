    .text
    .globl trmv
    .type trmv,@function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
trmv:
    xorq    %r8, %r8            # i = 0
.Louter:
    cmpq    %rdi, %r8
    jge     .Ldone

    movq    %r8, %rax
    imulq   %rdi, %rax          # rax = i*n
    leaq    (%rsi,%rax,8), %r9  # r9 = row pointer L + i*n

    leaq    1(%r8), %r10        # r10 = len = i+1
    movq    %r10, %r11
    andq    $-4, %r11           # r11 = vectorizable count (multiple of 4)

    xorq    %rax, %rax          # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator

.Lvec:
    cmpq    %r11, %rax
    jge     .Lvec_done
    vmovupd (%r9,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Lvec
.Lvec_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0  # xmm0[0] = horizontal sum of vector part

.Lscalar:
    cmpq    %r10, %rax
    jge     .Lstore
    vmovsd  (%r9,%rax,8), %xmm1
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Lscalar

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)
    incq    %r8
    jmp     .Louter

.Ldone:
    vzeroupper
    ret

    .size trmv, .-trmv
