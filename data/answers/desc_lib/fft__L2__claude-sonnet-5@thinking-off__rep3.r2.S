# fft.S
# void fft(long n, const double *tw, const double *x, double *y)
#
# Recursive radix-2 Cooley-Tukey FFT (decimation in time).

    .text
    .globl fft
    .type fft, @function
fft:
    # rdi=n, rsi=tw, rdx=x, rcx=y   (SysV args: n, tw, x, y)
    movq    %rdx, %r10      # save x
    movq    %rcx, %r11      # save y

    movq    %r10, %rcx      # x -> rcx (fft_rec's x arg)
    movq    %r11, %r9       # y -> r9  (fft_rec's y arg)
    movq    $1, %rdx        # tw_stride = 1
    movq    $1, %r8         # xstride = 1

    call    fft_rec
    ret
    .size fft, .-fft

    .text
    .type fft_rec, @function
fft_rec:
    # rdi = n
    # rsi = tw
    # rdx = tw_stride
    # rcx = x
    # r8  = xstride
    # r9  = y
    cmpq    $1, %rdi
    jne     .Lrec_general

    # Base case: n == 1, y[0..1] = x[0..1]
    movq    (%rcx), %rax
    movq    8(%rcx), %r10
    movq    %rax, (%r9)
    movq    %r10, 8(%r9)
    ret

.Lrec_general:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r11        # n
    sarq    $1, %r11          # h = n/2

    # Compute total stack bytes needed: fixed(80) + 32*h, round up to 16.
    movq    %r11, %rbx
    shlq    $5, %rbx          # 32*h
    addq    $80, %rbx
    addq    $15, %rbx
    andq    $-16, %rbx

    subq    %rbx, %rsp

    movq    %rdi, -8(%rbp)    # n
    movq    %rsi, -16(%rbp)   # tw
    movq    %rdx, -24(%rbp)   # tw_stride
    movq    %rcx, -32(%rbp)   # x
    movq    %r8,  -40(%rbp)   # xstride
    movq    %r9,  -48(%rbp)   # y
    movq    %r11, -56(%rbp)   # h

    movq    %rsp, %r10        # ye pointer
    movq    %r11, %rax        # h
    shlq    $4, %rax          # 16*h
    leaq    (%r10, %rax), %r12 # yo pointer = ye + 16*h

    movq    %r10, -64(%rbp)   # save ye ptr
    movq    %r12, -72(%rbp)   # save yo ptr

    # --- Recursive call for even part ---
    movq    -56(%rbp), %rdi    # h
    movq    -16(%rbp), %rsi    # tw
    movq    -24(%rbp), %rdx
    shlq    $1, %rdx            # tw_stride*2
    movq    -32(%rbp), %rcx     # x
    movq    -40(%rbp), %r8
    shlq    $1, %r8             # xstride*2
    movq    -64(%rbp), %r9      # ye
    call    fft_rec

    # --- Recursive call for odd part ---
    movq    -56(%rbp), %rdi    # h
    movq    -16(%rbp), %rsi    # tw
    movq    -24(%rbp), %rdx
    shlq    $1, %rdx
    movq    -32(%rbp), %rcx    # x
    movq    -40(%rbp), %r8     # xstride
    movq    %r8, %rax
    shlq    $4, %rax           # xstride*16 bytes (one complex element offset)
    addq    %rax, %rcx         # x + offset -> x's odd element
    shlq    $1, %r8            # xstride*2
    movq    -72(%rbp), %r9     # yo
    call    fft_rec

    # --- Combine step ---
    movq    -56(%rbp), %r13     # h  (loop count)
    movq    -16(%rbp), %r14     # tw base
    movq    -24(%rbp), %r15     # tw_stride (original, NOT doubled)

    xorq    %r10, %r10          # k = 0

.Lcombine_loop:
    cmpq    %r13, %r10
    jge     .Lcombine_done

    movq    %r10, %r9
    imulq   %r15, %r9           # k * tw_stride
    shlq    $4, %r9              # * 16 bytes (2 doubles * 8 bytes)
    leaq    (%r14, %r9), %r9     # tw pointer for this k

    movsd   (%r9), %xmm0         # tw_re
    movsd   8(%r9), %xmm1        # tw_im

    movq    %r10, %r8
    shlq    $4, %r8              # k*16

    movq    -64(%rbp), %r9       # ye base
    addq    %r8, %r9             # ye + k*16
    movsd   (%r9), %xmm2          # ye_re
    movsd   8(%r9), %xmm3         # ye_im

    movq    -72(%rbp), %r9        # yo base
    addq    %r8, %r9              # yo + k*16
    movsd   (%r9), %xmm4          # yo_re
    movsd   8(%r9), %xmm5         # yo_im

    # complex multiply t = tw * yo
    movsd   %xmm0, %xmm6
    mulsd   %xmm4, %xmm6          # tw_re*yo_re
    movsd   %xmm1, %xmm7
    mulsd   %xmm5, %xmm7          # tw_im*yo_im
    subsd   %xmm7, %xmm6          # t_re

    movsd   %xmm0, %xmm7
    mulsd   %xmm5, %xmm7          # tw_re*yo_im
    movsd   %xmm1, %xmm8
    mulsd   %xmm4, %xmm8          # tw_im*yo_re
    addsd   %xmm8, %xmm7          # t_im

    movsd   %xmm2, %xmm8
    addsd   %xmm6, %xmm8          # y_re_lo = ye_re + t_re
    movsd   %xmm3, %xmm9
    addsd   %xmm7, %xmm9          # y_im_lo = ye_im + t_im

    movsd   %xmm2, %xmm10
    subsd   %xmm6, %xmm10         # y_re_hi = ye_re - t_re
    movsd   %xmm3, %xmm11
    subsd   %xmm7, %xmm11         # y_im_hi = ye_im - t_im

    movq    -48(%rbp), %r9        # y base
    addq    %r8, %r9              # y + k*16
    movsd   %xmm8, (%r9)
    movsd   %xmm9, 8(%r9)

    movq    -56(%rbp), %r9        # h
    addq    %r10, %r9             # k + h
    shlq    $4, %r9                # (k+h)*16
    movq    -48(%rbp), %rax
    addq    %r9, %rax
    movsd   %xmm10, (%rax)
    movsd   %xmm11, 8(%rax)

    incq    %r10
    jmp     .Lcombine_loop

.Lcombine_done:
    movq    %rbp, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size fft_rec, .-fft_rec
