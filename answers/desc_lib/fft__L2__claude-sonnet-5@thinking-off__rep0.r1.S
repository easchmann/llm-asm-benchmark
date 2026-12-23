/* x86-64 AT&T syntax, recursive radix-2 decimation-in-time FFT.
 *
 * void fft(long n, const double *tw, const double *x, double *y)
 *
 * Internal recursive helper:
 *   fft_rec(n, tw, tw_stride, x, x_stride, y)
 *     rdi = n            (power of two, >=1)
 *     rsi = tw           (pointer to complex twiddle array base)
 *     rdx = tw_stride    (step between consecutive logical twiddle
 *                         entries, in units of complex numbers)
 *     rcx = x            (pointer to complex input)
 *     r8  = x_stride     (step between consecutive logical x entries,
 *                         in units of complex numbers)
 *     r9  = y            (pointer to complex output, n contiguous
 *                         complex numbers, i.e. stride 1)
 *
 * Recurrence:
 *   n == 1: y[0] = x[0]
 *   n  > 1: h = n/2
 *     e = fft_rec(h, tw, 2*tw_stride, x,            2*x_stride)
 *     o = fft_rec(h, tw, 2*tw_stride, x+x_stride,   2*x_stride)
 *     for k in [0,h):
 *        t          = tw[k*tw_stride] * o[k]
 *        y[k]       = e[k] + t
 *        y[k+h]     = e[k] - t
 *
 * Complex multiply (a+bi)*(c+di) = (ac-bd) + (ad+bc)i
 */

    .text
    .globl fft
    .type fft, @function
    .type fft_rec, @function

# ---------------------------------------------------------------------------
# void fft(long n, const double *tw, const double *x, double *y)
# Just forwards to fft_rec with stride 1 for tw and x.
# ---------------------------------------------------------------------------
fft:
    # incoming: rdi=n, rsi=tw, rdx=x, rcx=y
    # fft_rec wants: rdi=n, rsi=tw, rdx=tw_stride, rcx=x, r8=x_stride, r9=y
    mov %rcx, %r9          # y
    mov %rdx, %rcx          # x
    mov $1, %rdx            # tw_stride = 1
    mov $1, %r8              # x_stride = 1
    jmp fft_rec
    .size fft, .-fft

# ---------------------------------------------------------------------------
# fft_rec: see header above.
# ---------------------------------------------------------------------------
fft_rec:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    # 6 pushes (48 bytes) + return address (8 bytes) => rsp % 16 == 0 at entry of body.

    cmp $1, %rdi
    jne .Lgeneral

    # ---- base case: n == 1 ----
    movupd (%rcx), %xmm0
    movupd %xmm0, (%r9)
    jmp .Ldone

.Lgeneral:
    # n >= 2, h = n/2
    mov %rdi, %r10
    sar $1, %r10             # r10 = h

    # Save the logical parameters we need to keep across recursive calls
    # into callee-saved registers:
    mov %rsi, %r12           # tw
    mov %rdx, %r13           # tw_stride
    mov %rcx, %r14           # x
    mov %r8,  %r15           # x_stride
    mov %r9,  %rbx           # y
    mov %r10, %rbp           # h

    # Allocate stack space for buffers e[h] and o[h] (each h complex numbers,
    # 16 bytes per complex number) => total 32*h bytes, plus 16 bytes for
    # saving e_base/o_base pointers across the recursive calls.
    mov %rbp, %rax
    shl $5, %rax              # rax = 32*h
    add $16, %rax
    sub %rax, %rsp

    # e_base = rsp + 16, o_base = e_base + 16*h
    lea 16(%rsp), %r11
    mov %rbp, %rax
    shl $4, %rax               # 16*h
    lea (%r11, %rax), %r9

    mov %r11, (%rsp)           # save e_base
    mov %r9,  8(%rsp)          # save o_base

    # ---- recursive call for even part ----
    mov %rbp, %rdi               # n = h
    mov %r12, %rsi                # tw
    mov %r13, %rdx
    shl $1, %rdx                   # tw_stride*2
    mov %r14, %rcx                 # x
    mov %r15, %r8
    shl $1, %r8                     # x_stride*2
    mov (%rsp), %r9                  # y = e_base
    call fft_rec

    # ---- recursive call for odd part ----
    mov %rbp, %rdi
    mov %r12, %rsi
    mov %r13, %rdx
    shl $1, %rdx
    mov %r15, %rax
    shl $4, %rax                     # x_stride*16 bytes
    lea (%r14, %rax), %rcx             # x + x_stride (in elements)
    mov %r15, %r8
    shl $1, %r8
    mov 8(%rsp), %r9                    # y = o_base
    call fft_rec

    # ---- combine ----
    mov (%rsp), %r11               # e_base
    mov 8(%rsp), %r14                # o_base (x no longer needed, reuse r14)
    xor %rcx, %rcx                    # k = 0

.Lcombine_loop:
    cmp %rbp, %rcx
    jge .Lcombine_done

    # load tw[k*tw_stride]  (complex: two doubles)
    mov %rcx, %rax
    imul %r13, %rax            # rax = k * tw_stride
    shl $4, %rax                 # *16 bytes per complex
    movupd (%r12, %rax), %xmm0    # xmm0 = {tw_re, tw_im}

    # load o[k]
    mov %rcx, %rax
    shl $4, %rax
    movupd (%r14, %rax), %xmm1     # xmm1 = {o_re, o_im}

    # complex multiply: t = tw * o
    # t_re = tw_re*o_re - tw_im*o_im
    # t_im = tw_re*o_im + tw_im*o_re
    movapd %xmm0, %xmm2
    unpcklpd %xmm0, %xmm0            # xmm0 = {tw_re, tw_re}
    unpckhpd %xmm2, %xmm2             # xmm2 = {tw_im, tw_im}

    movapd %xmm1, %xmm3
    mulpd %xmm0, %xmm1                 # xmm1 = {tw_re*o_re, tw_re*o_im}
    mulpd %xmm2, %xmm3                  # xmm3 = {tw_im*o_re, tw_im*o_im}

    # need: t_re = xmm1.lo - xmm3.hi ; t_im = xmm1.hi + xmm3.lo
    movapd %xmm3, %xmm4
    shufpd $1, %xmm3, %xmm4              # xmm4 = {xmm3.hi, xmm3.lo} = {tw_im*o_im, tw_im*o_re}

    movapd %xmm1, %xmm5
    subpd %xmm4, %xmm5                    # xmm5.lo = tw_re*o_re - tw_im*o_im = t_re ; xmm5.hi = garbage
    addpd %xmm4, %xmm1                     # xmm1.hi = tw_re*o_im + tw_im*o_re = t_im ; xmm1.lo = garbage

    movsd %xmm5, %xmm9                      # xmm9.lo = t_re
    unpckhpd %xmm1, %xmm9                    # xmm9 = {t_re, t_im}

    # load e[k]
    mov %rcx, %rax
    shl $4, %rax
    movupd (%r11, %rax), %xmm10               # xmm10 = {e_re, e_im}

    movapd %xmm10, %xmm11
    addpd %xmm9, %xmm11                          # xmm11 = e + t  -> y[k]
    movapd %xmm10, %xmm12
    subpd %xmm9, %xmm12                           # xmm12 = e - t  -> y[k+h]

    # store y[k] and y[k+h]
    mov %rcx, %rax
    shl $4, %rax
    movupd %xmm11, (%rbx, %rax)

    mov %rcx, %rax
    add %rbp, %rax
    shl $4, %rax
    movupd %xmm12, (%rbx, %rax)

    inc %rcx
    jmp .Lcombine_loop

.Lcombine_done:
    mov %rbp, %rax
    shl $5, %rax                  # 32*h  (buffer size)
    add $16, %rax                  # + 16 for saved e_base/o_base slots
    add %rax, %rsp

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size fft_rec, .-fft_rec
