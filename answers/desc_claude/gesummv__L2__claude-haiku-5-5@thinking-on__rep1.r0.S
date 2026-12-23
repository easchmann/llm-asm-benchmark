# gesummv: y = alpha*A*x + beta*B*x
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# System V AMD64 register assignment on entry:
#   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B,
#   rcx = tmp, r8 = x, r9 = y
#
# Only caller-saved registers are used, so nothing needs to be preserved.
# SSE2 only (no AVX, so no vzeroupper is needed). Unaligned loads are used
# throughout, so no alignment is assumed.

        .text
        .globl  gesummv
        .type   gesummv, @function

gesummv:
        testq   %rdi, %rdi
        jle     .Lret

        movq    %rdi, %r11              # r11 = n (constant)
        movq    %rdi, %rdi              # rdi reused as outer row counter (= n)

.Lrow:
        xorpd   %xmm2, %xmm2            # acc for A*x (row i)
        xorpd   %xmm3, %xmm3            # acc for B*x (row i)
        xorl    %r10d, %r10d            # j = 0

        movq    %r11, %rax
        andq    $-2, %rax               # rax = n rounded down to even

        # ---- vectorized inner loop: two elements per iteration ----
.Lvec:
        cmpq    %rax, %r10
        jge     .Lvecdone
        movupd  (%r8,%r10,8), %xmm4     # x[j], x[j+1]
        movupd  (%rsi,%r10,8), %xmm5    # A[i][j], A[i][j+1]
        mulpd   %xmm4, %xmm5
        addpd   %xmm5, %xmm2
        movupd  (%rdx,%r10,8), %xmm6    # B[i][j], B[i][j+1]
        mulpd   %xmm4, %xmm6
        addpd   %xmm6, %xmm3
        addq    $2, %r10
        jmp     .Lvec
.Lvecdone:

        # horizontal reduction: xmm4 = sum of A-accumulator lanes
        movapd  %xmm2, %xmm4
        unpckhpd %xmm4, %xmm4
        addsd   %xmm2, %xmm4            # xmm4[0] = sumA
        # xmm5 = sum of B-accumulator lanes
        movapd  %xmm3, %xmm5
        unpckhpd %xmm5, %xmm5
        addsd   %xmm3, %xmm5            # xmm5[0] = sumB

        # ---- scalar tail for odd n ----
        cmpq    %r11, %r10
        jge     .Ltaildone
        movsd   (%r8,%r10,8), %xmm6     # x[j]
        movsd   (%rsi,%r10,8), %xmm7    # A[i][j]
        mulsd   %xmm6, %xmm7
        addsd   %xmm7, %xmm4
        movsd   (%rdx,%r10,8), %xmm7    # B[i][j]
        mulsd   %xmm6, %xmm7
        addsd   %xmm7, %xmm5
.Ltaildone:

        # tmp[i] = (A x)_i
        movsd   %xmm4, (%rcx)
        # y[i] = alpha * (A x)_i + beta * (B x)_i
        mulsd   %xmm0, %xmm4
        mulsd   %xmm1, %xmm5
        addsd   %xmm5, %xmm4
        movsd   %xmm4, (%r9)

        # advance to next row
        addq    $8, %rcx
        addq    $8, %r9
        movq    %r11, %rax
        shlq    $3, %rax                # rax = n * 8 (row stride in bytes)
        addq    %rax, %rsi
        addq    %rax, %rdx

        decq    %rdi
        jnz     .Lrow

.Lret:
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
