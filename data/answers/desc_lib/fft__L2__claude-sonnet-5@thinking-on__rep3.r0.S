# x86-64 AT&T syntax, System V ABI
# void fft(long n, const double *tw, const double *x, double *y)
#
# Implements a recursive radix-2 Cooley-Tukey DFT (decimation in time):
#   y_k       = E_k + tw_k * O_k        for 0 <= k < n/2
#   y_{k+n/2} = E_k - tw_k * O_k
# where E = FFT_{n/2}(even samples of x), O = FFT_{n/2}(odd samples of x),
# and tw_k (k = 0 .. n/2-1) is exactly the twiddle table given by the caller.
# The twiddle table and the x array are accessed with an internal stride
# (doubling at every recursion level) so that the same precomputed `tw`
# array can be reused for every sub-problem, matching tw_m = omega^m with
# omega = e^{-2 pi i / n_top}.

.text

.globl fft
.type fft, @function
fft:
    # rdi = n, rsi = tw, rdx = x, rcx = y
    mov $1, %r8          # tw_stride (in complex units) = 1
    mov $1, %r9          # x_stride  (in complex units) = 1
    jmp fft_rec
.size fft, .-fft

# Internal recursive worker.
# rdi = n
# rsi = tw   (pointer to complex tw[0] at this level)
# rdx = x    (pointer to complex x[0] at this level, strided)
# rcx = y    (contiguous output buffer, n complex numbers)
# r8  = tw_stride (complex-number units)
# r9  = x_stride  (complex-number units)
.type fft_rec, @function
fft_rec:
    cmp $1, %rdi
    jne .Lrecurse

    # base case: y[0] = x[0] (one complex number = 16 bytes)
    movupd (%rdx), %xmm0
    movupd %xmm0, (%rcx)
    ret

.Lrecurse:
    mov %rdi, %rax
    shr $1, %rax             # rax = n2 = n/2

    sub $72, %rsp
    mov %rax, 0(%rsp)        # n2
    mov %rsi, 8(%rsp)        # tw
    mov %r8, 16(%rsp)        # tw_stride (this level, original)
    mov %rcx, 24(%rsp)       # y

    mov %rax, %r10
    shl $4, %r10
    add %rcx, %r10
    mov %r10, 32(%rsp)       # y2 = y + n2*16

    mov %r9, %r11
    shl $4, %r11
    add %rdx, %r11
    mov %r11, 40(%rsp)       # x_odd = x + x_stride*16

    mov %r8, %r10
    add %r8, %r10
    mov %r10, 48(%rsp)       # tw_stride2 = tw_stride*2

    mov %r9, %r10
    add %r9, %r10
    mov %r10, 56(%rsp)       # x_stride2 = x_stride*2

    # call1: E = fft(n2, tw, x_even=x, y) with doubled strides
    mov %rax, %rdi           # n2
    # rsi (tw) and rdx (x) and rcx (y) already correct
    mov 48(%rsp), %r8
    mov 56(%rsp), %r9
    call fft_rec

    # call2: O = fft(n2, tw, x_odd, y2) with doubled strides
    mov 0(%rsp), %rdi
    mov 8(%rsp), %rsi
    mov 40(%rsp), %rdx
    mov 32(%rsp), %rcx
    mov 48(%rsp), %r8
    mov 56(%rsp), %r9
    call fft_rec

    # combination step
    mov 0(%rsp), %r8         # n2 (loop bound)
    mov 8(%rsp), %r9         # tw base (this level)
    mov 16(%rsp), %r10
    shl $4, %r10              # tw byte-step = tw_stride*16
    mov 24(%rsp), %r11       # y  (lower half, holds E)
    mov 32(%rsp), %rax       # y2 (upper half, holds O)
    xor %rcx, %rcx            # k = 0

.Lcombine_loop:
    cmp %r8, %rcx
    jge .Lcombine_done

    movsd   (%r9), %xmm0     # a = tw.re
    movsd  8(%r9), %xmm1     # b = tw.im
    movsd   (%rax), %xmm2    # c = O.re
    movsd  8(%rax), %xmm3    # d = O.im

    movsd %xmm0, %xmm4
    mulsd %xmm2, %xmm4        # a*c
    movsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5        # b*d
    subsd %xmm5, %xmm4        # t.re = a*c - b*d

    movsd %xmm0, %xmm5
    mulsd %xmm3, %xmm5        # a*d
    movsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6        # b*c
    addsd %xmm6, %xmm5        # t.im = a*d + b*c

    movsd   (%r11), %xmm6    # Ere
    movsd  8(%r11), %xmm7    # Eim

    movsd %xmm6, %xmm2
    addsd %xmm4, %xmm2
    movsd %xmm2, (%r11)       # y_lower.re = Ere + t.re

    movsd %xmm7, %xmm2
    addsd %xmm5, %xmm2
    movsd %xmm2, 8(%r11)      # y_lower.im = Eim + t.im

    movsd %xmm6, %xmm2
    subsd %xmm4, %xmm2
    movsd %xmm2, (%rax)       # y_upper.re = Ere - t.re

    movsd %xmm7, %xmm2
    subsd %xmm5, %xmm2
    movsd %xmm2, 8(%rax)      # y_upper.im = Eim - t.im

    add $16, %r11
    add $16, %rax
    add %r10, %r9
    inc %rcx
    jmp .Lcombine_loop

.Lcombine_done:
    add $72, %rsp
    ret
.size fft_rec, .-fft_rec
