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
 *
 * All complex numbers are stored as two consecutive doubles (re, im),
 * 16 bytes each. Strides are measured in units of complex numbers
 * (so multiply by 16 to get a byte offset).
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
    mov %rcx, %r9           # y
    mov %rdx, %rcx           # x
    mov $1, %rdx              # tw_stride = 1
    mov $1, %r8                # x_stride = 1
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
    movsd (%rcx), %xmm0
    movsd 8(%rcx), %xmm1
    movsd %xmm0, (%r9)
    movsd %xmm1, 8(%r9)
    jmp .Ldone

.Lgeneral:
    # n >= 2, h = n/2
    mov %rdi, %r10
    sar $1, %r10              # r10 = h

    # Save the logical parameters we need to keep across recursive calls
    # into callee-saved registers:
    mov %rsi, %r12            # tw
    mov %rdx, %r13            # tw_stride
    mov %rcx, %r14            # x
    mov %r8,  %r15            # x_stride
    mov %r9,  %rbx            # y
    mov %r10, %rbp            # h

    # Allocate stack space for buffers e[h] and o[h] (each h complex numbers,
    # 16 bytes per complex number) => total 32*h bytes, plus 16 bytes for
    # saving e_base/o_base pointers across the recursive calls.
    # Keep 16-byte alignment: 32*h is already a multiple of 16; +16 keeps it so.
    mov %rbp, %rax
    shl $5, %rax               # rax = 32*h
    add $16, %rax
    sub %rax, %rsp

    # e_base = rsp + 16, o_base = e_base + 16*h
    lea 16(%rsp), %r11
    mov %rbp, %rax
    shl $4, %rax                # 16*h
    lea (%r11, %rax), %rax
    mov %r11, (%rsp)            # save e_base
    mov %rax, 8(%rsp)           # save o_base

    # ---- recursive call for even part ----
    mov %rbp, %rdi                # n = h
    mov %r12, %rsi                 # tw
    mov %r13, %rdx
    shl $1, %rdx                    # tw_stride*2
    mov %r14, %rcx                  # x
    mov %r15, %r8
    shl $1, %r8                      # x_stride*2
    mov (%rsp), %r9                   # y = e_base
    call fft_rec

    # ---- recursive call for odd part ----
    mov %rbp, %rdi
    mov %r12, %rsi
    mov %r13, %rdx
    shl $1, %rdx
    mov %r15, %rax
    shl $4, %rax                      # x_stride*16 bytes
    lea (%r14, %rax), %rcx              # x + x_stride (in elements, byte offset)
    mov %r15, %r8
    shl $1, %r8
    mov 8(%rsp), %r9                     # y = o_base
    call fft_rec

    # ---- combine ----
    mov (%rsp), %r11                # e_base
    mov 8(%rsp), %r14                 # o_base
    xor %rcx, %rcx                     # k = 0

.Lcombine_loop:
    cmp %rbp, %rcx
    jge .Lcombine_done

    # offset for tw[k*tw_stride] in bytes
    mov %rcx, %rax
    imul %r13, %rax             # rax = k * tw_stride
    shl $4, %rax                  # *16 bytes per complex
    movsd (%r12, %rax), %xmm0      # tw_re
    movsd 8(%r12, %rax), %xmm1      # tw_im

    # offset for o[k] in bytes
    mov %rcx, %rax
    shl $4, %rax
    movsd (%r14, %rax), %xmm2       # o_re
    movsd 8(%r14, %rax), %xmm3       # o_im

    # complex multiply: t = tw * o
    # t_re = tw_re*o_re - tw_im*o_im
    # t_im = tw_re*o_im + tw_im*o_re
    movsd %xmm0, %xmm4
    mulsd %xmm2, %xmm4                # xmm4 = tw_re*o_re
    movsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5                 # xmm5 = tw_im*o_im
    subsd %xmm5, %xmm4                  # xmm4 = t_re

    movsd %xmm0, %xmm6
    mulsd %xmm3, %xmm6                   # xmm6 = tw_re*o_im
    movsd %xmm1, %xmm7
    mulsd %xmm2, %xmm7                    # xmm7 = tw_im*o_re
    addsd %xmm7, %xmm6                     # xmm6 = t_im

    # load e[k]
    mov %rcx, %rax
    shl $4, %rax
    movsd (%r11, %rax), %xmm8          # e_re
    movsd 8(%r11, %rax), %xmm9          # e_im

    movsd %xmm8, %xmm10
    addsd %xmm4, %xmm10                   # y_re_lo = e_re + t_re
    movsd %xmm9, %xmm11
    addsd %xmm6, %xmm11                    # y_im_lo = e_im + t_im

    movsd %xmm8, %xmm12
    subsd %xmm4, %xmm12                      # y_re_hi = e_re - t_re
    movsd %xmm9, %xmm13
    subsd %xmm6, %xmm13                       # y_im_hi = e_im - t_im

    # store y[k]
    mov %rcx, %rax
    shl $4, %rax
    movsd %xmm10, (%rbx, %rax)
    movsd %xmm11, 8(%rbx, %rax)

    # store y[k+h]
    mov %rcx, %rax
    add %rbp, %rax
    shl $4, %rax
    movsd %xmm12, (%rbx, %rax)
    movsd %xmm13, 8(%rbx, %rax)

    inc %rcx
    jmp .Lcombine_loop

.Lcombine_done:
    mov %rbp, %rax
    shl $5, %rax                   # 32*h  (buffer size)
    add $16, %rax                   # + 16 for saved e_base/o_base slots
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
