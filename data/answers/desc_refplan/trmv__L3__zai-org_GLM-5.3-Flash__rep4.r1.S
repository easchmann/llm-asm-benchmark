# void trmv(long n, const double *L, const double *x, const double *y)
# y = L * x, L lower triangular (row-major, n x n), upper entries ignored.
# GNU assembler, AT&T syntax, System V x86-64.

    .text
    .globl  trmv
    .type   trmv, @function
    .p2align 4
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    mov     %rdi, %rax
    shl     $3, %rax            # rax = 8*n (row stride in bytes)
    xor     %r8d, %r8d          # r8 = i = 0

.Lrow:
    mov     %r8, %r10
    inc     %r10                # r10 = i + 1  (number of valid entries in row)
    mov     %r10, %r11
    and     $-4, %r11           # r11 = (i+1) & ~3  (end of vectorized part)

    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator = 0
    xor     %r9d, %r9d          # r9 = j = 0

.Lvec:
    cmp     %r11, %r9
    jae     .Lreduce
    vmovupd (%rdx,%r9,8), %ymm1          # ymm1 = x[j..j+3]
    vmulpd  (%rsi,%r9,8), %ymm1, %ymm1   # ymm1 = L[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0          # four-lane partial sums
    add     $4, %r9
    jmp     .Lvec

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0          # lanes: [p0+p2, p1+p3]
    vhaddpd %xmm0, %xmm0, %xmm0          # total dot product in lane 0

    # scalar remainder: j = r11 .. i
    mov     %r11, %r9
.Lscalar:
    cmp     %r10, %r9
    jae     .Lstore
    vmovsd  (%rsi,%r9,8), %xmm1
    vmulsd  (%rdx,%r9,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %r9
    jmp     .Lscalar

.Lstore:
    vmovsd  %xmm0, (%rcx)
    add     $8, %rcx                    # advance y pointer
    add     %rax, %rsi                  # advance to next row of L
    inc     %r8
    cmp     %rdi, %r8
    jb      .Lrow

    vzeroupper
    ret
    .size   trmv, .-trmv
