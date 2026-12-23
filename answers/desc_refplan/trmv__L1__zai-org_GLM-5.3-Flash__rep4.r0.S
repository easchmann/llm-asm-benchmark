# void trmv(long n, const double *L, const double *x, double *y)
# Computes y[i] = sum_{j=0..i} L[i][j]*x[j], L row-major, lower triangle used.
# GNU assembler, AT&T syntax, System V x86-64, AVX (no AVX-512).

    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    mov     %rdi, %rax              # rax = n
    shl     $3, %rax                # rax = 8*n (row stride in bytes)
    xor     %r8, %r8                # r8 = i = 0

.Louter:
    cmp     %rdi, %r8               # i >= n ?
    jae     .Ldone

    lea     1(%r8), %r10            # r10 = i + 1 (number of used entries)
    mov     %r10, %r11
    and     $-4, %r11               # r11 = (i+1) & ~3 (vector tail bound)

    vxorpd  %ymm0, %ymm0, %ymm0    # accumulator
    xor     %r9, %r9                # r9 = j = 0

.Lvec:
    cmp     %r11, %r9               # j >= r11 ?
    jae     .Lreduce
    vmovupd (%rsi,%r9,8), %ymm1     # L[i][j .. j+3]
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %r9
    jmp     .Lvec

.Lreduce:
    # horizontal sum of the four partial sums in ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

    vxorpd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2     # xmm2 = vector partial sum

.Lscalar:
    cmp     %r10, %r9               # j >= i+1 ?
    jae     .Lstore
    vmovsd  (%rdx,%r9,8), %xmm3     # x[j]
    vmulsd  (%rsi,%r9,8), %xmm3, %xmm3   # L[i][j] * x[j]
    vaddsd  %xmm3, %xmm2, %xmm2
    inc     %r9
    jmp     .Lscalar

.Lstore:
    vmovsd  %xmm2, (%rcx,%r8,8)     # y[i] = sum
    add     %rax, %rsi              # advance row pointer by 8*n
    inc     %r8
    jmp     .Louter

.Ldone:
    vzeroupper
    ret
    .size   trmv, .-trmv
