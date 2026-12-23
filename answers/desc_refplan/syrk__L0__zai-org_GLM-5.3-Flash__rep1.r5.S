# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# System V AMD64: n=%rdi, m=%rsi, alpha=xmm0, beta=xmm1, C=%rdx, A=%rcx
# Computes C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k] for j <= i.
#
# Reduction of the 8-lane ymm accumulator (all 8 lanes must contribute):
#   vextractf128 high half -> xmm4 = (a4, a5, a6, a7)... actually (a4, a5) plus
#   (a6, a7); as a 128-bit vector it is lanes 4..7 shifted down: (a4, a5, a6, a7).
#   vaddpd %xmm4,%xmm2     -> (a0+a4, a1+a5, a2+a6, a3+a7) in xmm2
#   vhaddpd %xmm2,%xmm2    -> both lanes equal the total sum; lane 0 is used.
# The scalar tail is accumulated in a separate xmm register, because any
# VEX.128 instruction with an XMM destination (e.g. vhaddpd) zeroes the upper
# 128 bits of the destination, which here is harmless (vector part is done),
# but the tail must not be folded into ymm2 while it still holds lanes.

    .text
    .p2align 4
    .globl syrk
    .type  syrk, @function
syrk:
    push %rbx
    mov  %rsi, %rbx              # rbx = m & -4  (length of vector part)
    and  $-4, %rbx
    mov  %rdx, %r9               # r9 = current row of C
    mov  %rcx, %r8               # r8 = current row i of A
    xor  %edx, %edx              # rdx = i = 0
.Lrow:
    mov  %rcx, %r10              # r10 = row j of A, restart at A each row i
    xor  %r11d, %r11d            # r11 = j = 0
.Lcol:
    vxorpd %ymm2, %ymm2, %ymm2   # ymm2 = vector dot-product accumulator
    vxorpd %xmm3, %xmm3, %xmm3   # xmm3 = scalar tail accumulator
    xor  %eax, %eax              # rax = k = 0
    test %rbx, %rbx
    je   .Lscalar
.Lvec:
    vmovupd (%r8,%rax,8), %ymm4  # A[i][k..k+3]
    vmovupd (%r10,%rax,8), %ymm5 # A[j][k..k+3]
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2
    add  $4, %rax
    cmp  %rbx, %rax
    jb   .Lvec
.Lscalar:
    cmp  %rsi, %rax              # k < m ?
    jae  .Ldotdone
.Lsloop:
    vmovsd (%r8,%rax,8), %xmm4   # A[i][k]
    vmulsd (%r10,%rax,8), %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3   # accumulate tail separately (keeps ymm2 intact)
    inc  %rax
    cmp  %rsi, %rax
    jb   .Lsloop
.Ldotdone:
    vextractf128 $1, %ymm2, %xmm4   # xmm4 = (a4, a5, a6, a7)
    vaddpd %xmm4, %xmm2, %xmm2   # xmm2 = (a0+a4, a1+a5, a2+a6, a3+a7)
    vhaddpd %xmm2, %xmm2, %xmm2  # both lanes = full sum of the 8 vector lanes
    vaddsd %xmm3, %xmm2, %xmm2   # lane0 = vector sum + scalar tail
    vmulsd %xmm2, %xmm0, %xmm4   # xmm4 = alpha * dot
    vmulsd (%r9,%r11,8), %xmm1, %xmm3   # beta * C[i][j]
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%r9,%r11,8)
    inc  %r11
    lea  (%r10,%rsi,8), %r10     # next row j of A
    cmp  %rdx, %r11              # while (j <= i)
    jbe  .Lcol
    inc  %rdx
    lea  (%r9,%rdi,8), %r9       # next row of C
    lea  (%r8,%rsi,8), %r8       # next row i of A
    cmp  %rdi, %rdx              # while (i < n)
    jb   .Lrow
    pop  %rbx
    vzeroupper
    ret
    .size syrk, .-syrk
