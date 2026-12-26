# void gesummv(long n, double alpha, double beta, const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# Computes: y = alpha * A * x + beta * B * x
#   A, B : n x n row-major (element (i,j) at i*n + j)
#   x, y : vectors of length n (y is output only)
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses AVX (256-bit) instructions; no AVX-512, no calls.
#
# Register usage:
#   Stack args: rdi = n, xmm0 = alpha, xmm1 = beta, rdx = A, rcx = B,
#               r8 = tmp, r9 = x, 8(%rsp) = y
#   r10 = n, r11 = i, rsi = rowA pointer, rdi = rowB pointer,
#   rax = y pointer, r8 = n*8 (row stride in bytes), rcx/rdx = j loop
#   xmm2 = alpha, xmm7 = beta (preserved through inner dot products)
#   ymm3/ymm4 = vector accumulators for A-row / B-row dot products
#   xmm5/xmm6 = scalar accumulators for remainder elements

    .text
    .globl gesummv
    .type  gesummv, @function

gesummv:
    # Save scalar alpha/beta from their ABI registers before the loops
    # clobber xmm0/xmm1.
    vmovapd  %xmm0, %xmm2              # xmm2 = alpha
    vmovapd  %xmm1, %xmm7              # xmm7 = beta

    movq     %rdi, %r10                # r10 = n
    movq     %rdx, %rsi                # rsi = rowA = A
    movq     %rcx, %rdi                # rdi = rowB = B
    movq     8(%rsp), %rax             # rax = y (first stack argument)
    movq     %r10, %r8
    shlq     $3, %r8                   # r8 = n * 8 = row stride in bytes
    xorl     %r11d, %r11d              # i = 0

.Lrow_loop:
    # ---------------------------------------------------------------
    # For row i compute:
    #   sumA = dot(rowA, x)   sumB = dot(rowB, x)
    # done together in one pass over x.
    # ---------------------------------------------------------------
    vxorpd   %ymm3, %ymm3, %ymm3       # vector accumulator for A row
    vxorpd   %ymm4, %ymm4, %ymm4       # vector accumulator for B row
    vxorpd   %xmm5, %xmm5, %xmm5       # scalar accumulator for A row
    vxorpd   %xmm6, %xmm6, %xmm6       # scalar accumulator for B row
    xorl     %ecx, %ecx                # j = 0

.Lvec_dot:
    leaq     4(%rcx), %rdx             # rdx = j + 4
    cmpq     %r10, %rdx
    ja       .Lscalar_tail             # fewer than 4 elements left
    vmovupd  (%r9,%rcx,8), %ymm0       # ymm0 = x[j..j+3]
    vmulpd   (%rsi,%rcx,8), %ymm0, %ymm1
    vaddpd   %ymm1, %ymm3, %ymm3       # accA += rowA[j..j+3] * x[j..j+3]
    vmulpd   (%rdi,%rcx,8), %ymm0, %ymm1
    vaddpd   %ymm1, %ymm4, %ymm4       # accB += rowB[j..j+3] * x[j..j+3]
    movl     %edx, %ecx                # j += 4
    jmp      .Lvec_dot

.Lscalar_tail:
    cmpq     %r10, %rcx
    jae      .Ldot_done

.Lscalar_loop:
    vmovsd   (%r9,%rcx,8), %xmm0       # xmm0 = x[j]
    vmulsd   (%rsi,%rcx,8), %xmm0, %xmm1
    vaddsd   %xmm1, %xmm5, %xmm5       # accA += rowA[j] * x[j]
    vmulsd   (%rdi,%rcx,8), %xmm0, %xmm1
    vaddsd   %xmm1, %xmm6, %xmm6       # accB += rowB[j] * x[j]
    incl     %ecx
    cmpq     %r10, %rcx
    jb       .Lscalar_loop

.Ldot_done:
    # ---------------------------------------------------------------
    # Horizontal sums: totalA = sum(accA), totalB = sum(accB)
    # ---------------------------------------------------------------
    vextractf128 $1, %ymm3, %xmm0
    vaddpd   %xmm0, %xmm3, %xmm3       # lane0 = a0+a2, lane1 = a1+a3
    vpermilpd $1, %xmm3, %xmm0
    vaddsd   %xmm0, %xmm3, %xmm3       # xmm3 = totalA
    vextractf128 $1, %ymm4, %xmm0
    vaddpd   %xmm0, %xmm4, %xmm4
    vpermilpd $1, %xmm4, %xmm0
    vaddsd   %xmm0, %xmm4, %xmm4       # xmm4 = totalB

    # ---------------------------------------------------------------
    # y[i] = alpha * totalA + beta * totalB
    # ---------------------------------------------------------------
    vmulsd   %xmm2, %xmm3, %xmm3       # alpha * sumA
    vmulsd   %xmm7, %xmm4, %xmm4       # beta * sumB
    vaddsd   %xmm4, %xmm3, %xmm3
    vmovsd   %xmm3, (%rax)             # y[i] = result
    addq     $8, %rax

    # Advance to the next row of A and B
    addq     %r8, %rsi
    addq     %r8, %rdi
    incq     %r11                      # i++
    cmpq     %r10, %r11
    jb       .Lrow_loop

    vzeroupper
    ret

    .size gesummv, .-gesummv
