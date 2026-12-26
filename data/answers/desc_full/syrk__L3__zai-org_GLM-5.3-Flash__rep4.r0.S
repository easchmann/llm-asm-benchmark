# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# C = beta*C + alpha*A*A^T, lower triangle only (j <= i), row-major.
# C: n x n, A: n x m.  System V AMD64: n=rdi, m=rsi, alpha=xmm0, beta=xmm1,
# C=rdx, A=rcx.
#
# Strategy: for every i (row of C), for every j <= i, compute the dot product
# of row i of A with row j of A.  The dot product is accumulated in two AVX
# accumulators (blocks of 4 doubles, two blocks per iteration), a possible
# leftover block of 4, and finally a scalar tail.  The result is then
# alpha*dot + beta*C[i][j] via a scalar FMA, stored back.
#
# Only SSE2/AVX/AVX2/FMA3 instructions are used, no AVX-512, no calls.

    .text
    .globl syrk
    .type  syrk, @function
syrk:
    push  %rbp
    push  %rbx
    push  %r12
    push  %r13
    push  %r14
    push  %r15
    sub   $8, %rsp                  # keep stack 16-byte aligned

    # Broadcast scalars: ymm15 = {alpha,...}, ymm14 = {beta,...}
    vbroadcastsd %xmm0, %ymm15
    vbroadcastsd %xmm1, %ymm14

    mov   %rsi, %rbp
    and   $-8, %rbp                 # rbp = m & ~7  (doubles handled by pair loop)

    mov   %rcx, %r13                # r13 = pA_row_i (base of A)
    mov   %rdx, %r14                # r14 = pC_row_i (base of C)
    xor   %ebx, %ebx                # i = 0

.Li_loop:
    xor   %r12d, %r12d              # j = 0
.Lj_loop:
    # r9 = A + j*m  (base of row j of A)
    mov   %r12, %rax
    imul  %rsi, %rax
    lea   (%rcx,%rax,8), %r9

    vxorpd %ymm8, %ymm8, %ymm8      # acc0 = 0
    vxorpd %ymm9, %ymm9, %ymm9      # acc1 = 0
    xor   %r10d, %r10d              # k = 0 (element index)

.Lpair:
    cmp   %rbp, %r10                # while (k < m & ~7)
    jae   .Lone4
    vmovupd (%r13,%r10,8), %ymm0    # a[k .. k+3]
    vmovupd (%r9,%r10,8),  %ymm1    # b[k .. k+3]
    vfmadd231pd %ymm1, %ymm0, %ymm8 # acc0 += a*b
    vmovupd 32(%r13,%r10,8), %ymm2  # a[k+4 .. k+7]
    vmovupd 32(%r9,%r10,8),  %ymm3  # b[k+4 .. k+7]
    vfmadd231pd %ymm3, %ymm2, %ymm9 # acc1 += a*b
    add   $8, %r10
    jmp   .Lpair

.Lone4:
    test  $4, %esi                  # if (m & 4)
    jz    .Lscalar
    vmovupd (%r13,%r10,8), %ymm0
    vmovupd (%r9,%r10,8),  %ymm1
    vfmadd231pd %ymm1, %ymm0, %ymm8 # acc0 += a*b
    add   $4, %r10

.Lscalar:
    cmp   %rsi, %r10                # scalar tail: k < m
    jae   .Ldot_done
.Lscalar_loop:
    vmovsd (%r13,%r10,8), %xmm0
    vmovsd (%r9,%r10,8),  %xmm1
    vfmadd231sd %xmm1, %xmm0, %xmm8 # acc += a[k]*b[k]
    inc   %r10
    cmp   %rsi, %r10
    jb    .Lscalar_loop

.Ldot_done:
    # Horizontal reduction of acc0 + acc1 (showing actual AT&T order below)
    vextractf128 $1, %ymm8, %xmm0   # xmm0  = a2,a3
    vextractf128 $1, %ymm9, %xmm1   # xmm1  = b2,b3
    vaddpd %xmm8, %xmm0, %xmm0      # xmm0  = a0+a2, a1+a3
    vaddpd %xmm9, %xmm1, %xmm1      # xmm1  = b0+b2, b1+b3
    vaddpd %xmm1, %xmm0, %xmm0      # xmm0  = S0, S1
    vpermilpd $1, %xmm0, %xmm1      # xmm1  = S1, S0
    vaddsd %xmm1, %xmm0, %xmm0      # xmm0 low = dot

    # result = alpha*dot + beta*C[i][j]
    vmulsd %xmm15, %xmm0, %xmm0     # xmm0 = alpha * dot
    vmovsd (%r14,%r12,8), %xmm1     # C[i][j]
    vfmadd231sd %xmm1, %xmm14, %xmm0  # xmm0 = beta*C[i][j] + alpha*dot
    vmovsd %xmm0, (%r14,%r12,8)     # C[i][j] = result

    inc   %r12
    cmp   %rbx, %r12
    jbe   .Lj_loop                  # loop while j <= i (lower triangle incl. diag)

    add   %rsi, %r13                # pA_row_i += m
    add   %rdi, %r14                # pC_row_i += n
    inc   %rbx
    cmp   %rdi, %rbx
    jb    .Li_loop

    vzeroupper
    add   $8, %rsp
    pop   %r15
    pop   %r14
    pop   %r13
    pop   %r12
    pop   %rbx
    pop   %rbp
    ret

    .size syrk, . - syrk
    .section .note.GNU-stack, "", @progbits

# Intel-form comments for the AT&T FMA operand orders used above:
#   vfmadd231pd %ymm1, %ymm0, %ymm8  =>  ymm8 = ymm0 * ymm1 + ymm8  (acc += a*b)
#   vfmadd231sd %xmm1, %xmm14, %xmm0 =>  xmm0 = xmm14 * xmm1 + xmm0
#                                        (beta*C0 + alpha*dot)
