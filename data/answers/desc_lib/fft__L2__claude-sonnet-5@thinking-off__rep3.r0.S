# fft.S
# void fft(long n, const double *tw, const double *x, double *y)
#
# Recursive radix-2 Cooley-Tukey FFT (decimation in time).
#
# Internal helper signature (all in registers, SysV-like custom convention
# but implemented manually via our own recursive calls using a fixed
# argument layout passed in registers):
#
#   fft_rec(n, tw, tw_stride, x, xstride, y)
#
# Args (as actually passed to fft_rec):
#   rdi = n          (size of this sub-transform, power of two)
#   rsi = tw         (pointer to global twiddle table, n0/2 complex numbers)
#   rdx = tw_stride  (stride, in complex-number units, to index tw)
#   rcx = x          (pointer to input complex array for this call)
#   r8  = xstride    (stride, in complex-number units, between consecutive
#                      logical input elements)
#   r9  = y          (pointer to output complex array, contiguous, n elems)
#
# Recurrence:
#   if n == 1:
#       y[0] = x[0]   (one complex number: two doubles)
#   else:
#       h = n/2
#       fft_rec(h, tw, tw_stride*2, x,          xstride*2, ye)   // temp buf
#       fft_rec(h, tw, tw_stride*2, x+xstride,  xstride*2, yo)   // temp buf
#       for k in [0, h):
#           t = tw[k*tw_stride] * yo[k]           (complex multiply)
#           y[k]   = ye[k] + t
#           y[k+h] = ye[k] - t
#
# x is indexed as complex numbers with stride xstride, i.e. the j-th
# logical element's real/imag parts are at x[2*j*xstride] / x[2*j*xstride+1].
#
# tw is indexed as tw[2*(k*tw_stride)] / tw[2*(k*tw_stride)+1].
#
# Temp buffers ye, yo (each h complex numbers = 2*h doubles) are allocated
# on the stack for this frame.
#
# fft(n, tw, x, y) just calls fft_rec(n, tw, 1, x, 1, y).

    .text
    .globl fft
    .type fft, @function
fft:
    # rdi=n, rsi=tw, rdx=x, rcx=y   (SysV args: n, tw, x, y)
    # Set up call to fft_rec(n, tw, tw_stride=1, x, xstride=1, y)
    movq    %rdx, %r10      # save x
    movq    %rcx, %r11      # save y

    movq    %rdi, %rdi      # n stays in rdi
    movq    %rsi, %rsi      # tw stays in rsi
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

    # Base case: n == 1 : y[0..1] = x[0..1]
    movq    (%rcx), %rax
    movq    8(%rcx), %r10
    movq    %rax, (%r9)
    movq    %r10, 8(%r9)
    ret

.Lrec_general:
    # Save all incoming args; we need a stack frame with temp buffers.
    # h = n/2
    # Need 16*h bytes for ye (8*h) and yo (8*h) complex doubles each,
    # i.e. ye: h complex numbers = 2*h doubles = 16*h bytes
    #      yo: h complex numbers = 2*h doubles = 16*h bytes
    # total = 32*h bytes. Plus we need to save callee's own args across
    # the two recursive calls (since fft_rec clobbers registers).
    #
    # Frame layout (relative to our rbp, which we set to a stable base
    # after allocation):
    #   We'll use a standard prologue: push rbp; mov rsp,rbp; then
    #   sub rsp, frame_size (aligned to 16).
    #
    # Saved slots (all 8 bytes), stored below rbp:
    #   [rbp-8]   = n
    #   [rbp-16]  = tw
    #   [rbp-24]  = tw_stride
    #   [rbp-32]  = x
    #   [rbp-40]  = xstride
    #   [rbp-48]  = y
    #   [rbp-56]  = h
    #   [rbp-64]  = ye pointer
    #   [rbp-72]  = yo pointer
    #
    # Then temp buffers (ye, yo) follow after that fixed area, sized
    # dynamically based on h.  Total stack needed = 72 (fixed) + 32*h,
    # rounded up to a multiple of 16, plus 16 for push rbp/alignment
    # bookkeeping handled naturally by sub.

    pushq   %rbp
    movq    %rsp, %rbp

    # Save incoming args into local slots first (before further pushes),
    # using temporary negative offsets from rbp. We allocate the fixed
    # area (72 bytes, round to 80 for alignment) plus variable part.

    movq    %rdi, %rax        # n
    movq    %rax, %r11        # keep n in r11 for h computation
    sarq    $1, %r11          # h = n/2

    # Compute total stack bytes needed: fixed(80) + 32*h, round up to 16.
    movq    %r11, %rbx
    shlq    $5, %rbx          # 32*h
    addq    $80, %rbx
    addq    $15, %rbx
    andq    $-16, %rbx

    subq    %rbx, %rsp

    # Now store saved values at fixed offsets from rbp (negative).
    movq    %rdi, -8(%rbp)    # n
    movq    %rsi, -16(%rbp)   # tw
    movq    %rdx, -24(%rbp)   # tw_stride
    movq    %rcx, -32(%rbp)   # x
    movq    %r8,  -40(%rbp)   # xstride
    movq    %r9,  -48(%rbp)   # y
    movq    %r11, -56(%rbp)   # h

    # ye buffer starts at rsp (bottom of allocated area), size 16*h bytes
    # yo buffer starts right after ye, size 16*h bytes
    movq    %rsp, %r10        # ye pointer
    movq    %r11, %rax        # h
    shlq    $4, %rax          # 16*h
    leaq    (%r10, %rax), %r12 # yo pointer = ye + 16*h

    movq    %r10, -64(%rbp)   # save ye ptr
    movq    %r12, -72(%rbp)   # save yo ptr

    # If h == 0 (n==1 shouldn't reach here since handled above), but
    # n is power of two >=1, and we only get here if n>1, so h>=1.

    # --- Recursive call for even part ---
    # fft_rec(h, tw, tw_stride*2, x, xstride*2, ye)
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
    # fft_rec(h, tw, tw_stride*2, x + xstride (in complex units => +2*xstride*8 bytes), xstride*2, yo)
    movq    -56(%rbp), %rdi    # h
    movq    -16(%rbp), %rsi    # tw
    movq    -24(%rbp), %rdx
    shlq    $1, %rdx
    movq    -32(%rbp), %rcx    # x
    movq    -40(%rbp), %r8     # xstride
    # offset in bytes = xstride * 2 (doubles per complex) * 8 (bytes per double)
    movq    %r8, %rax
    shlq    $4, %rax           # xstride*16
    addq    %rax, %rcx         # x + offset  -> x's odd element
    shlq    $1, %r8            # xstride*2
    movq    -72(%rbp), %r9     # yo
    call    fft_rec

    # --- Combine step ---
    # for k in [0,h): t = tw[k*tw_stride]*yo[k]; y[k]=ye[k]+t; y[k+h]=ye[k]-t
    movq    -56(%rbp), %r13     # h  (loop count, also used for y[k+h] offset)
    movq    -16(%rbp), %r14     # tw base
    movq    -24(%rbp), %r15     # tw_stride (original, NOT doubled)
    movq    -64(%rbp), %rbx     # ye ptr (will advance by 16 per iter)
    movq    -72(%rbp), %r12     # yo ptr (will advance by 16 per iter)
    movq    -48(%rbp), %rax     # y ptr (base)

    xorq    %r10, %r10          # k = 0

.Lcombine_loop:
    cmpq    %r13, %r10
    jge     .Lcombine_done

    # compute tw offset: tw + (k * tw_stride) * 2 doubles * 8 bytes
    movq    %r10, %r9
    imulq   %r15, %r9           # k * tw_stride
    shlq    $4, %r9              # * 16 bytes (2 doubles * 8 bytes)
    leaq    (%r14, %r9), %r9     # tw pointer for this k

    movsd   (%r9), %xmm0         # tw_re
    movsd   8(%r9), %xmm1        # tw_im

    movq    %rbx, %r9
    movq    %r10, %r8
    shlq    $4, %r8
    addq    %r8, %r9             # ye[k] addr = ye + k*16
    # (ye pointer is base; we index via r10*16 each time instead of advancing)

    movq    -64(%rbp), %r9       # reload ye base
    movq    %r10, %r8
    shlq    $4, %r8
    addq    %r8, %r9             # ye + k*16
    movsd   (%r9), %xmm2          # ye_re
    movsd   8(%r9), %xmm3         # ye_im

    movq    -72(%rbp), %r9        # yo base
    addq    %r8, %r9              # yo + k*16  (same k*16 offset)
    movsd   (%r9), %xmm4          # yo_re
    movsd   8(%r9), %xmm5         # yo_im

    # complex multiply t = tw * yo
    # t_re = tw_re*yo_re - tw_im*yo_im
    # t_im = tw_re*yo_im + tw_im*yo_re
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

    # y[k] = ye + t ; y[k+h] = ye - t
    movsd   %xmm2, %xmm8
    addsd   %xmm6, %xmm8          # y_re_lo = ye_re + t_re
    movsd   %xmm3, %xmm9
    addsd   %xmm7, %xmm9          # y_im_lo = ye_im + t_im

    movsd   %xmm2, %xmm10
    subsd   %xmm6, %xmm10         # y_re_hi = ye_re - t_re
    movsd   %xmm3, %xmm11
    subsd   %xmm7, %xmm11         # y_im_hi = ye_im - t_im

    movq    -48(%rbp), %r9        # y base
    movq    %r10, %r8
    shlq    $4, %r8
    addq    %r8, %r9              # y + k*16
    movsd   %xmm8, (%r9)
    movsd   %xmm9, 8(%r9)

    movq    -56(%rbp), %r8        # h
    addq    %r10, %r8             # k + h
    shlq    $4, %r8                # (k+h)*16
    movq    -48(%rbp), %r9
    addq    %r8, %r9
    movsd   %xmm10, (%r9)
    movsd   %xmm11, 8(%r9)

    incq    %r10
    jmp     .Lcombine_loop

.Lcombine_done:
    movq    %rbp, %rsp
    popq    %rbp
    ret

    .size fft_rec, .-fft_rec
