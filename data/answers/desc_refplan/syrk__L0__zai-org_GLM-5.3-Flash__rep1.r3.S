# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# System V AMD64: n=%rdi, m=%rsi, alpha=xmm0, beta=xmm1, C=%rdx, A=%rcx
# Computes C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k] for j <= i.
#
# Horizontal reduction of the 8-lane ymm accumulator:
#   1) fold the two 128-bit halves together with vaddpd
#      -> (b0,b1,b2,b3) = (a0+a4, a1+a5, a2+a6, a3+a7)
#   2) vpermilpd $5 swaps adjacent elements: (b1,b0,b3,b2);
#      adding gives pair sums duplicated: (b0+b1, b1+b0, b2+b3, b3+b2)
#   3) vhaddpd xmm,xmm adds the even pair to the odd pair:
#      full sum of all 8 lanes in the low 64 bits.
#   (NOTE: vpermilpd $3 would give (b1,b1) -- imm bit0 selects lane 0's
#    source and bit1 selects lane 1's source -- which is NOT a swap.)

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
    vxorpd %ymm2, %ymm2, %ymm2   # ymm2 = dot-product accumulator (8 lanes)
    xor  %eax, %eax              # rax = k = 0
    test %rbx, %rbx
    je   .Lscalar
.Lvec:
    vmovupd (%r8,%rax,8), %ymm3  # A[i][k..k+3]
    vmovupd (%r10,%rax,8), %ymm4 # A[j][k..k+3]
    vmulpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    add  $4, %rax
    cmp  %rbx, %rax
    jb   .Lvec
.Lscalar:
    cmp  %rsi, %rax
    jae  .Ldotdone
.Lsloop:
    vmovsd (%r8,%rax,8), %xmm3   # A[i][k]
    vmulsd (%r10,%rax,8), %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2   # accumulate into lane 0
    inc  %rax
    cmp  %rsi, %rax
    jb   .Lsloop
.Ldotdone:
    # Full horizontal sum of the 8 lanes of ymm2.
    vextractf128 $1, %ymm2, %xmm3    # xmm3 = (a4, a5, a6, a7)
    vaddpd    %xmm3, %xmm2, %xmm2    # xmm2 = (a0+a4, a1+a5, a2+a6, a3+a7)
    vpermilpd $5, %xmm2, %xmm3       # xmm3 = (b1, b0) where b = xmm2 halves
                                     #      = (a1+a5, a0+a4, a3+a7, a2+a6)
    vaddpd    %xmm3, %xmm2, %xmm2    # xmm2 = (t, t, u, u)
                                     #   t = a0+a1+a4+a5, u = a2+a3+a6+a7
    vhaddpd   %xmm2, %xmm2, %xmm3    # xmm3 = (u+t, u+t) = full dot product
    vmulsd %xmm0, %xmm3, %xmm2       # xmm2 = alpha * d
    vmulsd (%r9,%r11,8), %xmm1, %xmm3   # xmm3 = beta * C[i][j]
    vaddsd %xmm2, %xmm3, %xmm3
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
