# void trmv(long n, const double *L, const double *x, double *y)
# y = L x, L lower triangular (row-major, only j <= i used).
# GNU assembler, AT&T syntax, System V x86-64 Linux.
# Uses AVX (256-bit) with separate multiply and add.

    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    # %rdi = n, %rsi = L, %rdx = x, %rcx = y
    mov     %rdi, %rax
    shl     $3, %rax            # %rax = 8*n : row stride in bytes
    xor     %r8d, %r8d          # %r8 = i (row index)

.Lrow_loop:
    cmp     %rdi, %r8
    jge     .Ldone

    lea     1(%r8), %r10        # %r10 = i + 1 (entries used in this row)
    mov     %r10, %r11
    and     $-4, %r11           # %r11 = (i+1) & -4 : vectorizable count

    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator
    xor     %r9d, %r9d          # %r9 = j

.Lvec_loop:
    cmp     %r11, %r9
    jge     .Lreduce
    vmovupd (%rsi,%r9,8), %ymm1 # L[i][j..j+3]
    vmovupd (%rdx,%r9,8), %ymm2 # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %r9
    jmp     .Lvec_loop

.Lreduce:
    # reduce the four-lane partial sums to a scalar in %xmm0 lane 0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # [a0+a2, a1+a3]
    vhaddpd %xmm0, %xmm0, %xmm0     # lane0 = grand total

    # scalar tail: j from %r11 while j <= i
    vxorpd  %xmm2, %xmm2, %xmm2
    mov     %r11, %r9

.Lscalar_loop:
    cmp     %r10, %r9
    jge     .Lstore
    vmovsd  (%rsi,%r9,8), %xmm1     # L[i][j]
    vmulsd  (%rdx,%r9,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    inc     %r9
    jmp     .Lscalar_loop

.Lstore:
    vaddsd  %xmm2, %xmm0, %xmm0     # add tail sum
    vmovsd  %xmm0, (%rcx,%r8,8)     # y[i] = sum

    inc     %r8
    add     %rax, %rsi              # advance row pointer by 8*n bytes
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size   trmv, . - trmv
