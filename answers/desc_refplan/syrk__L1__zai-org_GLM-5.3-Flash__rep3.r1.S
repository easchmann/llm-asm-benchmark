# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# C: n x n row-major, A: n x m row-major.
# C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k], only for j <= i.
#
# GNU assembler, AT&T syntax, System V ABI.
# Registers on entry: rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A.
#
# Register usage:
#   rbx : callee-saved; holds m & -4 (vector width limit)
#   r9  : pointer to current row of C (advances by 8*n per row)
#   rdx : row index i (rdx was C on entry, saved into r9 first)
#   r8  : pointer to row i of A (advances by 8*m per row)
#   r10 : pointer to row j of A (restarts at A each row, advances by 8*m)
#   r11 : column index j
#   rax : dot-product index k
#   ymm2 : accumulator, ymm3/ymm4 : temporaries

    .text
    .globl syrk
    .type syrk, @function
syrk:
    push  %rbx
    mov   %rsi, %rbx            # rbx = m & -4
    and   $-4, %rbx
    mov   %rdx, %r9             # r9 = C row pointer (starts at C)
    mov   %rcx, %r8             # r8 = A row-i pointer (starts at A)
    xor   %edx, %edx            # i = 0 (rdx was C, already saved in r9)

.Lrow:                          # for each row i
    mov   %rcx, %r10            # r10 = A row-j pointer, restart at A
    xor   %r11d, %r11d            # j = 0

.Lcol:                          # for j = 0 .. i (lower triangle incl. diagonal)
    vxorpd %ymm2, %ymm2, %ymm2      # zero accumulator
    xor   %eax, %eax            # k = 0
    test  %rbx, %rbx
    je    .Lscalar

.Lvec:                          # vector part: k = 0 .. (m & -4) step 4
    vmovupd (%r8,%rax,8), %ymm3
    vmovupd (%r10,%rax,8), %ymm4
    vmulpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    add   $4, %rax
    cmp   %rbx, %rax
    jb    .Lvec

    # reduce ymm2 (lanes s0..s3) to the full sum in the low 64 bits.
    # Note: the 128-bit vhaddpd version with duplicated operands is WRONG
    # (dest[127:64] is a copy of dest[63:0], losing two lanes); the
    # 256-bit vhaddpd handles all four lanes in two steps:
    #   step 1: [63:0]=s0+s1, [127:64]=s2+s3 (duplicated in both 128-bit halves)
    #   step 2: [63:0]=(s0+s1)+(s2+s3) = full sum
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2      # lanes s_k = t_k + t_{k+4}
    vhaddpd %ymm2, %ymm2, %ymm2
    vhaddpd %ymm2, %ymm2, %ymm2

.Lscalar:                       # scalar tail: k = (m & -4) .. m-1
    cmp   %rsi, %rax
    jae   .Lstore
.Ltail:
    vmovsd (%r8,%rax,8), %xmm3
    vmulsd (%r10,%rax,8), %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    inc   %rax
    cmp   %rsi, %rax
    jb    .Ltail

.Lstore:                        # C[i][j] = beta*C[i][j] + alpha*d
    vmulsd %xmm2, %xmm0, %xmm2      # alpha * d
    vmovsd (%r9,%r11,8), %xmm3      # C[i][j]
    vmulsd %xmm1, %xmm3, %xmm3      # beta * C[i][j]
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%r9,%r11,8)

    lea   (%r10,%rsi,8), %r10       # advance A row-j pointer by 8*m
    inc   %r11
    cmp   %rdx, %r11
    jle   .Lcol                 # continue while j <= i

    lea   (%r9,%rdi,8), %r9         # advance C row pointer by 8*n
    lea   (%r8,%rsi,8), %r8         # advance A row-i pointer by 8*m
    inc   %rdx
    cmp   %rdi, %rdx
    jb    .Lrow                 # continue while i < n

    pop   %rbx
    vzeroupper
    ret
    .size syrk, .-syrk
