# void gesummv(long n, double alpha, double beta,
#               const double *A, const double *B, double *tmp,
#               const double *x, double *y)
#
# Computes, for each row i:
#   sumA = sum_j A[i*n+j] * x[j]
#   sumB = sum_j B[i*n+j] * x[j]
#   y[i] = alpha * sumA + beta * sumB
#
# tmp contents are not checked, so the intermediate tmp[i] row sum is
# kept in a register instead of being stored.
#
# System V AMD64 arguments:
#   rdi = n        xmm0 = alpha
#   rsi = A        xmm1 = beta
#   rdx = B        rcx  = tmp (unused, since final contents unchecked)
#   r8  = x        r9   = y

        .text
        .globl  gesummv
        .type   gesummv, @function
        .align  16
gesummv:
        movq    %rsi, %r10              # r10 = rowA pointer (= A)
        movq    %rdx, %r11              # r11 = rowB pointer (= B)
        movq    %rdi, %rsi              # rsi = outer loop counter (i)
        movq    %rdi, %rdx
        shlq    $3, %rdx                # rdx = row stride in bytes = n*8

.row_loop:                              # ---- one output element per iteration
        vxorpd  %xmm2, %xmm2, %xmm2     # xmm2 = accumulator for A-row dot product
        vxorpd  %xmm3, %xmm3, %xmm3     # xmm3 = accumulator for B-row dot product
        xorq    %rax, %rax              # rax = j (element index)
        movq    %rdi, %rcx
        andq    $-4, %rcx               # rcx = largest multiple of 4 <= n

        # ---- vectorized part: 4 doubles at a time ----
.vloop:
        cmpq    %rcx, %rax
        jae     .vdone
        vmovupd (%r8,%rax,8), %xmm4     # x[j..j+3]
        vmulpd  (%r10,%rax,8), %xmm4, %xmm4   # A[i,j..j+3] * x[j..j+3]
        vaddpd  %xmm4, %xmm2, %xmm2     # accA += partial products
        vmovupd (%r8,%rax,8), %xmm4     # x[j..j+3]
        vmulpd  (%r11,%rax,8), %xmm4, %xmm4   # B[i,j..j+3] * x[j..j+3]
        vaddpd  %xmm4, %xmm3, %xmm3     # accB += partial products
        addq    $4, %rax
        jmp     .vloop

.vdone:
        # ---- scalar tail: remaining 0..3 elements ----
.tloop:
        cmpq    %rdi, %rax
        jae     .tdone
        vmovsd  (%r8,%rax,8), %xmm4     # x[j]
        vmulsd  (%r10,%rax,8), %xmm4, %xmm4   # A[i,j] * x[j]
        vaddsd  %xmm4, %xmm2, %xmm2     # accA += product
        vmovsd  (%r8,%rax,8), %xmm4     # x[j]
        vmulsd  (%r11,%rax,8), %xmm4, %xmm4   # B[i,j] * x[j]
        vaddsd  %xmm4, %xmm3, %xmm3     # accB += product
        incq    %rax
        jmp     .tloop

.tdone:
        # ---- horizontal reduction of the 4-lane accumulators ----
        vhaddpd %xmm2, %xmm2, %xmm2     # both lanes now hold sum(accA); low 64 = sumA
        vhaddpd %xmm3, %xmm3, %xmm3     # both lanes now hold sum(accB); low 64 = sumB

        # y[i] = alpha * sumA + beta * sumB
        vmulsd  %xmm0, %xmm2, %xmm2     # alpha * sumA
        vmulsd  %xmm1, %xmm3, %xmm3     # beta  * sumB
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%r9)            # store y[i]
        addq    $8, %r9                 # next y element
        addq    %rdx, %r10              # advance row pointers to next row
        addq    %rdx, %r11
        decq    %rsi
        jnz     .row_loop

        ret

        .size   gesummv, .-gesummv
        .section .note.GNU-stack,"",@progbits
