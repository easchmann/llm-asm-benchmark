    .text
    .globl syrk
    .p2align 4
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
syrk:
    push %rbx
    mov  %rsi, %rbx                 # rbx = m & -4  (vector length)
    and  $-4, %rbx
    mov  %rdx, %r9                  # r9 = current row of C
    mov  %rcx, %r8                  # r8 = row i of A
    xor  %edx, %edx                 # rdx = i (row index)
.Lrow_loop:
    mov  %rcx, %r10                 # r10 = row j of A (restart at A for each i)
    xor  %r11d, %r11d               # r11 = j = 0
.Lcol_loop:
    # dot product d = sum_k A[i][k] * A[j][k]
    vxorps %ymm2, %ymm2, %ymm2      # vector accumulator (4 lane sums)
    vxorps %xmm4, %xmm4, %xmm4      # scalar-tail accumulator (kept separate:
                                    # a VEX 128-bit op would zero ymm2[255:128])
    xor  %eax, %eax                 # k = 0
    test %rbx, %rbx
    jz   .Lscalar_tail
.Lvec_loop:
    vmovupd (%r10,%rax,8), %ymm3    # A[j][k..k+3]
    vmulpd  (%r8,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    add  $4, %rax
    cmp  %rbx, %rax
    jb   .Lvec_loop
.Lscalar_tail:
    mov  %rbx, %rax                 # k = m & -4 (or 0 if m < 4)
.Lscal_loop:
    cmp  %rsi, %rax
    jae  .Ldot_done
    vmovsd (%r10,%rax,8), %xmm3     # A[j][k]
    vmulsd (%r8,%rax,8), %xmm3, %xmm3
    vaddsd %xmm3, %xmm4, %xmm4
    inc  %rax
    jmp  .Lscal_loop
.Ldot_done:
    # horizontal reduction of ymm2 -> scalar in xmm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2     # [s0+s2, s1+s3]
    vhaddpd %xmm2, %xmm2, %xmm2     # [total, total]
    vaddsd  %xmm4, %xmm2, %xmm2     # add scalar-tail sum
    # C[i][j] = beta * C[i][j] + alpha * d
    vmulsd %xmm0, %xmm2, %xmm2      # alpha * d
    vmulsd (%r9,%r11,8), %xmm1, %xmm3   # beta * C[i][j]
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%r9,%r11,8)
    # advance row j of A
    lea  (%r10,%rsi,8), %r10
    inc  %r11
    cmp  %rdx, %r11                 # j <= i
    jle  .Lcol_loop
    # advance C row and row i of A
    lea  (%r9,%rdi,8), %r9
    lea  (%r8,%rsi,8), %r8
    inc  %rdx
    cmp  %rdi, %rdx                 # i < n
    jb   .Lrow_loop
    pop  %rbx
    vzeroupper
    ret
