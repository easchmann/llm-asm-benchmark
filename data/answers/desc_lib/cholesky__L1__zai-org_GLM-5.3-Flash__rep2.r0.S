# long cholesky(long n, double *A)
# A: n x n, row-major, element (i,j) at A[i*n + j]. Modified in place.
# Returns 0 on success, or j+1 where column j failed (d <= 0 or NaN).
# Uses SSE2/AVX/AVX2 (no AVX-512, no external calls).

    .text
    .globl  cholesky
    .type   cholesky, @function

# Register usage:
#   rbx = n
#   r12 = j (outer column index)
#   r13 = row stride in bytes (n * 8)
#   r14 = &A[j][0]
#   r9  = i (inner row index)
#   r11 = &A[i][0]
#   r10 = k (dot-product index), rcx = temp
#   ymm0/xmm0 = vector accumulator
#   ymm1/xmm1, xmm2 = vector temps
#   xmm4 = scalar remainder accumulator
#   xmm6 = d / row value
#   xmm7 = sqrt(d) (A[j][j])

cholesky:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx              # n
    movq    %rbx, %r13
    shlq    $3, %r13                # row stride in bytes = n*8
    xorl    %r12d, %r12d            # j = 0

.Ljloop:
    movq    %r12, %r14
    imulq   %r13, %r14              # j * rowstride
    addq    %rsi, %r14              # r14 = &A[j][0]

    vmovsd  (%r14,%r12,8), %xmm6    # d = A[j][j]

    # --- d -= sum_{k<j} A[j][k]^2 ---
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator
    vxorpd  %xmm4, %xmm4, %xmm4     # scalar remainder accumulator
    xorl    %r10d, %r10d            # k = 0
.Ljvec:
    leaq    4(%r10), %rcx
    cmpq    %r12, %rcx
    jg      .Ljscal
    vmovupd (%r14,%r10,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    movq    %rcx, %r10
    jmp     .Ljvec
.Ljscal:
    cmpq    %r12, %r10
    jge     .Ljsum
    vmovsd  (%r14,%r10,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm4
    incq    %r10
    jmp     .Ljscal
.Ljsum:
    # horizontal sum of ymm0 into xmm1
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm1
    vmovapd %xmm1, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm6, %xmm6     # d -= vector part
    vsubsd  %xmm4, %xmm6, %xmm6     # d -= scalar part

    # if (!(d > 0)) return j + 1
    vxorpd  %xmm4, %xmm4, %xmm4
    vcomisd %xmm4, %xmm6
    ja      .Ljok
    leaq    1(%r12), %rax
    jmp     .Lret
.Ljok:
    vsqrtsd %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, (%r14,%r12,8)    # A[j][j] = sqrt(d)

    # --- rows i = j+1 .. n-1 ---
    leaq    1(%r12), %r9
    cmpq    %rbx, %r9
    jge     .Ljnext
.Liloop:
    movq    %r9, %r11
    imulq   %r13, %r11
    addq    %rsi, %r11              # r11 = &A[i][0]

    vmovsd  (%r11,%r12,8), %xmm6    # val = A[i][j]

    # val -= sum_{k<j} A[i][k] * A[j][k]
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %xmm4, %xmm4, %xmm4
    xorl    %r10d, %r10d
.Livec:
    leaq    4(%r10), %rcx
    cmpq    %r12, %rcx
    jg      .Liscal
    vmovupd (%r11,%r10,8), %ymm1
    vmulpd  (%r14,%r10,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    movq    %rcx, %r10
    jmp     .Livec
.Liscal:
    cmpq    %r12, %r10
    jge     .Lisum
    vmovsd  (%r11,%r10,8), %xmm1
    vmulsd  (%r14,%r10,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm4
    incq    %r10
    jmp     .Liscal
.Lisum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm1
    vmovapd %xmm1, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm6, %xmm6     # val -= vector part
    vsubsd  %xmm4, %xmm6, %xmm6     # val -= scalar part
    vdivsd  %xmm7, %xmm6, %xmm6     # val /= A[j][j]
    vmovsd  %xmm6, (%r11,%r12,8)    # A[i][j] = val

    incq    %r9
    cmpq    %rbx, %r9
    jl      .Liloop
.Ljnext:
    incq    %r12
    cmpq    %rbx, %r12
    jl      .Ljloop

    xorl    %eax, %eax              # return 0
.Lret:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   cholesky, . - cholesky
