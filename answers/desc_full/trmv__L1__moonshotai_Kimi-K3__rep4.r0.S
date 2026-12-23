# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n, rsi = L, rdx = x, rcx = y
# Computes y[i] = sum_{j=0..i} L[i*n+j] * x[j]   (lower triangular mat-vec)

    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    xorl    %r8d, %r8d              # i = 0
    movq    %rsi, %r9               # r9 = pointer to current row L[i][0]

.Lrow:
    cmpq    %rdi, %r8
    jge     .Ldone
    leaq    1(%r8), %r10            # row length = i + 1

    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator = 0
    movq    %r10, %rax
    andq    $-4, %rax               # vec_end = length rounded down to multiple of 4
    xorl    %r11d, %r11d            # j = 0

.Lvec:                              # 4-wide dot product over full blocks
    cmpq    %rax, %r11
    jae     .Lvecdone
    vmovupd (%r9,%r11,8), %ymm1
    vmovupd (%rdx,%r11,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r11
    jmp     .Lvec

.Lvecdone:                          # horizontal sum of ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ltail:                             # remaining 0..3 elements
    cmpq    %r10, %r11
    jae     .Lstore
    vmovsd  (%r9,%r11,8), %xmm1
    vmulsd  (%rdx,%r11,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %r11
    jmp     .Ltail

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)     # y[i] = sum
    addq    $1, %r8                 # i++
    leaq    (%r9,%rdi,8), %r9       # advance row pointer by n elements
    jmp     .Lrow

.Ldone:
    vzeroupper
    ret
    .size   trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
