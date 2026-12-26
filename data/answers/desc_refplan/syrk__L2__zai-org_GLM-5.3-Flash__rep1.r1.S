# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# C = alpha * A * A^T + beta * C on the lower triangle (j <= i) of C.
# C is n x n, A is n x m, both row-major.
#
# GNU assembler, AT&T syntax, x86-64 System V, Linux.
# Uses AVX (256-bit, double precision) for the vector part of the dot
# products, no AVX-512, no external calls.

    .text
    .globl  syrk
    .type   syrk, @function
syrk:
    push    %rbx                        # callee-saved: holds m & -4

    # n = rdi, m = rsi, C = rdx, A = rcx, alpha = xmm0, beta = xmm1
    mov     %rsi, %rbx                  # rbx = m
    and     $-4,  %rbx                  # rbx = m & -4 (length of vector part)
    mov     %rdx, %r9                   # r9 = current row of C (starts at C)
    mov     %rcx, %r8                   # r8 = row i of A (starts at A)
    xor     %edx, %edx                  # rdx = row index i = 0

.Li_loop:                               # for i = 0 .. n-1
    mov     %rcx, %r10                  # r10 = row j of A (restarts at A each i)
    xor     %r11, %r11                  # r11 = j = 0

.Lj_loop:                               # for j = 0 .. i  (lower triangle incl. diagonal)
    vxorpd  %ymm2, %ymm2, %ymm2         # ymm2 = vector accumulator = 0
    xor     %eax, %eax                  # rax = k = 0
    test    %rbx, %rbx                  # m < 4 -> no vector part
    je      .Lscalar

.Lvec:                                  # vector part: k = 0 .. rbx-4, step 4
    vmovups (%r10,%rax,8), %ymm3        # ymm3 = A[j][k .. k+3]
    vmulpd  (%r8,%rax,8),  %ymm3, %ymm3 # ymm3 *= A[i][k .. k+3]
    vaddpd  %ymm3, %ymm2, %ymm2         # ymm2 += ymm3
    add     $4, %rax
    cmp     %rbx, %rax
    jb      .Lvec

.Lscalar:                               # reduce 4 lanes to a scalar
    vextractf128 $1, %ymm2, %xmm3       # xmm3 = lanes s2, s3
    vaddpd  %xmm2, %xmm3, %xmm3         # xmm3 = {s2+s0, s3+s1}
    vhaddpd %xmm3, %xmm3, %xmm4         # xmm4 = {s0+s1+s2+s3, same} (scalar sum)

    cmp     %rsi, %rax                  # scalar tail: k = rbx .. m-1
    jae     .Lstore
.Lsloop:
    vmovsd  (%r10,%rax,8), %xmm5        # xmm5 = A[j][k]
    vmulsd  (%r8,%rax,8),  %xmm5, %xmm5 # xmm5 *= A[i][k]
    vaddsd  %xmm5, %xmm4, %xmm4         # accumulate into scalar sum
    add     $1, %rax
    cmp     %rsi, %rax
    jb      .Lsloop

.Lstore:                                # C[i][j] = beta*C[i][j] + alpha*d
    vmovsd  (%r9,%r11,8),  %xmm3        # xmm3 = C[i][j]
    vmulsd  %xmm1, %xmm3, %xmm3         # xmm3 *= beta
    vmulsd  %xmm0, %xmm4, %xmm4         # xmm4 = d * alpha
    vaddsd  %xmm4, %xmm3, %xmm3         # xmm3 = beta*C + alpha*d
    vmovsd  %xmm3, (%r9,%r11,8)         # store back

    add     $1, %r11                    # j++
    lea     (%r10,%rsi,8), %r10         # r10 += 8*m (next row of A)
    cmp     %rdx, %r11                  # j <= i ?
    jle     .Lj_loop

    lea     (%r9,%rdi,8), %r9           # r9 += 8*n (next row of C)
    lea     (%r8,%rsi,8), %r8           # r8 += 8*m (next row of A)
    add     $1, %rdx                    # i++
    cmp     %rdi, %rdx                  # i < n ?
    jb      .Li_loop

    vzeroupper
    pop     %rbx
    ret
    .size   syrk, .-syrk
