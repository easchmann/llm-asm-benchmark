# void trmv(long n, const double *L, const double *x, double *y)
#
# y[i] = sum_{j=0..i} L[i*n + j] * x[j]
#
# GNU assembler, AT&T syntax, x86-64 System V Linux.
# Uses AVX (no AVX-512, no FMA needed).
    .text
    .globl trmv
    .type trmv, @function
trmv:
    # rdi = n, rsi = L (current row base), rdx = x, rcx = y
    xorl    %r8d, %r8d              # i = 0

.Lrow:
    leaq    1(%r8), %r9             # r9 = k = i + 1 (elements in this row)
    movq    %rdx, %r10              # r10 = x cursor for this row
    movq    %r9, %r11               # r11 = remaining element count

    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator
    vxorps  %xmm4, %xmm4, %xmm4     # scalar accumulator (for tail + result)

    cmpq    $4, %r11
    jl      .Ltail

.Lvec:
    vmovupd (%rsi), %ymm1           # L row elements
    vmovupd (%r10), %ymm2           # x elements
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %r10
    subq    $4, %r11
    cmpq    $4, %r11
    jge     .Lvec

.Ltail:
    testq   %r11, %r11
    jz      .Lhsum

.Lscal:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%r10), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm4
    addq    $8, %rsi
    addq    $8, %r10
    subq    $1, %r11
    jnz     %rip-relative-jnz-used-as-jmp-short-is-fine
.Lhsum:
    # horizontal sum of ymm0: both lanes end up holding the total
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm1     # pairs: [a0+b0, a1+b1]
    vhaddpd %xmm1, %xmm1, %xmm1     # each lane = total
    vaddsd  %xmm1, %xmm4, %xmm4     # add vector part to scalar part
    vmovsd  %xmm4, (%rcx)           # store y[i]
    addq    $8, %rcx

    # advance rsi from (L + i*n + k) to next row start (L + (i+1)*n)
    movq    %rdi, %rax
    subq    %r9, %rax               # n - k
    leaq    (%rax,%rax,8), %rax     # (n - k) * 8
    addq    %rax, %rsi

    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lrow

    vzeroupper
    ret
.Lsize_end:
    .size trmv, .Lsize_end - trmv
