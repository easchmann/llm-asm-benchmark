# void fft(long n, const double *tw, const double *x, double *y)
# System V AMD64 ABI, GNU as (AT&T syntax)
#
# y[k] = sum_{j=0}^{n-1} x[j] * w(j*k mod n)
# w(m) = tw[m]            for 0 <= m < n/2
# w(m) = -tw[m - n/2]     for n/2 <= m < n

        .text
        .globl  fft
        .type   fft, @function

fft:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbx              # rbx = n
        movq    %rsi, %r13              # r13 = tw
        movq    %rdx, %r14              # r14 = x
        movq    %rcx, %r15              # r15 = y (output cursor)

        cmpq    $1, %rbx
        jne     .Lgeneral

        # n == 1: w(0) = 1, so y[0] = x[0]
        movq    (%r14), %rax
        movq    %rax, (%r15)
        movq    8(%r14), %rax
        movq    %rax, 8(%r15)
        jmp     .Ldone

.Lgeneral:
        movq    %rbx, %r12
        shrq    $1, %r12                # r12 = half = n/2 (>= 1)
        xorl    %ebp, %ebp              # rbp = k = 0

.Lkloop:
        xorpd   %xmm8, %xmm8            # acc_re = 0
        xorpd   %xmm9, %xmm9            # acc_im = 0
        xorl    %r8d, %r8d              # r8 = idx = j*k mod n, starts at 0
        movq    %r14, %r10              # r10 = pointer to x[j]
        movq    %rbx, %r9               # r9 = j counter (n)

.Ljloop:
        movsd   (%r10), %xmm0           # xr
        movsd   8(%r10), %xmm1          # xi

        cmpq    %r12, %r8
        jae     .Lneg

        # idx < half: w = tw[idx]
        movq    %r8, %rax
        shlq    $4, %rax
        addq    %r13, %rax
        movsd   (%rax), %xmm2          # wr
        movsd   8(%rax), %xmm3         # wi
        jmp     .Lmul

.Lneg:
        # idx >= half: w = -tw[idx - half]
        movq    %r8, %rax
        subq    %r12, %rax
        shlq    $4, %rax
        addq    %r13, %rax
        xorpd   %xmm2, %xmm2
        subsd   (%rax), %xmm2          # wr = -tw.re
        xorpd   %xmm3, %xmm3
        subsd   8(%rax), %xmm3         # wi = -tw.im

.Lmul:
        # (xr + i*xi) * (wr + i*wi)
        # re = xr*wr - xi*wi
        movapd  %xmm0, %xmm4
        mulsd   %xmm2, %xmm4           # xr*wr
        movapd  %xmm1, %xmm5
        mulsd   %xmm3, %xmm5           # xi*wi
        subsd   %xmm5, %xmm4           # re
        addsd   %xmm4, %xmm8

        # im = xr*wi + xi*wr
        movapd  %xmm0, %xmm6
        mulsd   %xmm3, %xmm6           # xr*wi
        movapd  %xmm1, %xmm7
        mulsd   %xmm2, %xmm7           # xi*wr
        addsd   %xmm7, %xmm6           # im
        addsd   %xmm6, %xmm9

        # advance x pointer and idx = (idx + k) mod n
        addq    $16, %r10
        addq    %rbp, %r8
        cmpq    %rbx, %r8
        jb      1f
        subq    %rbx, %r8
1:
        decq    %r9
        jnz     .Ljloop

        movsd   %xmm8, (%r15)
        movsd   %xmm9, 8(%r15)
        addq    $16, %r15
        incq    %rbp
        cmpq    %rbx, %rbp
        jb      .Lkloop

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   fft, .-fft

        .section .note.GNU-stack,"",@progbits
