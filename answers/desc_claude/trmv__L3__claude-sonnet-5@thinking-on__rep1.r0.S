    .text
    .globl trmv
    .type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
trmv:
    testq   %rdi, %rdi
    jle     .Lret

    xorq    %r8, %r8          # i = 0
    movq    %rsi, %r11        # row_ptr = L + i*n (starts at L)

.Lrowloop:
    cmpq    %rdi, %r8
    jge     .Lret

    leaq    1(%r8), %r9       # count = i + 1  (number of valid elements in row)
    movq    %r9, %r10
    andq    $-4, %r10         # vlimit = count rounded down to multiple of 4

    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax        # j = 0

.Lvecloop:
    cmpq    %r10, %rax
    jge     .Lvecdone
    vmovupd (%r11,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Lvecloop

.Lvecdone:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # low qword of xmm0 now holds the vector sum

.Lscalarloop:
    cmpq    %r9, %rax
    jge     .Lstore
    vmovsd  (%r11,%rax,8), %xmm1
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Lscalarloop

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)

    leaq    (%r11,%rdi,8), %r11   # advance row pointer by n elements
    incq    %r8
    jmp     .Lrowloop

.Lret:
    ret

    .size trmv, .-trmv
