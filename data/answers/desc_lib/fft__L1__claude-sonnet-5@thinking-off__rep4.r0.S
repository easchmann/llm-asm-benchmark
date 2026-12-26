# fft.S
# void fft(long n, const double *tw, const double *x, double *y)
#
# Computes, for each k in [0, n):
#   y[k] = sum_{j=0}^{n-1} x[j] * w(j*k mod n)
# where w(m) = tw[m] for 0 <= m < n/2, and w(m) = -tw[m - n/2] for n/2 <= m < n
# (w(0) = 1 when n == 1, handled naturally since there's no tw and j*k mod n == 0
#  only reachable with j=0,k=0 contributing x[0]*w(0); we special-case n==1).
#
# Complex numbers stored interleaved: real at 2*i, imag at 2*i+1 (double each).
#
# Strategy: direct double loop over j,k computing idx = (j*k) mod n, then
# fetching w(idx) from tw (with sign flip if idx >= n/2), multiplying by x[j]
# (complex multiply), and accumulating into y[k].
#
# Registers (SysV calling convention):
#   rdi = n
#   rsi = tw
#   rdx = x
#   rcx = y
#
# We use:
#   r8  = n (kept)
#   r9  = tw
#   r10 = x
#   r11 = y
#   rax, rbx, r12, r13, r14, r15 as loop/temp registers
#
# Complex multiply: (xr + i*xi) * (wr + i*wi) = (xr*wr - xi*wi) + i*(xr*wi + xi*wr)

    .text
    .globl fft
    .type fft, @function
fft:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r8        # r8 = n
    mov     %rsi, %r9        # r9 = tw
    mov     %rdx, %r10       # r10 = x
    mov     %rcx, %r11       # r11 = y

    cmp     $1, %r8
    je      .Lspecial_n1

    # n/2 for sign/offset decisions
    mov     %r8, %rbp
    shr     $1, %rbp         # rbp = n/2

    xor     %r12, %r12       # r12 = k, loop 0..n-1
.Lk_loop:
    cmp     %r8, %r12
    jge     .Ldone

    # accumulator for y[k]: xmm0 = real, xmm1 = imag (we'll use xmm0 as [real, imag] packed)
    xorpd   %xmm0, %xmm0     # accum real
    xorpd   %xmm1, %xmm1     # accum imag

    xor     %r13, %r13       # r13 = j, loop 0..n-1
.Lj_loop:
    cmp     %r8, %r13
    jge     .Lj_done

    # compute idx = (j*k) mod n
    mov     %r13, %rax
    imul    %r12, %rax       # rax = j*k (could be large but n is power of 2, fits in 64 bits for reasonable n)
    # n is power of 2: mod n == and (n-1)
    mov     %r8, %r14
    dec     %r14             # r14 = n-1
    and     %r14, %rax       # rax = idx = (j*k) mod n

    # determine w(idx): if idx < n/2 -> tw[idx], else -> -tw[idx - n/2]
    xor     %r15, %r15       # sign flag: 0 = positive, 1 = negative
    mov     %rax, %r14       # r14 = idx
    cmp     %rbp, %r14
    jl      .Lidx_ok
    sub     %rbp, %r14       # idx -= n/2
    mov     $1, %r15         # sign = negative
.Lidx_ok:
    # load tw[idx]: real at tw + idx*16, imag at tw + idx*16 + 8
    lea     (%r9,%r14,8), %rax
    lea     (%rax,%r14,8), %rax   # rax = tw + idx*16  (idx*8 + idx*8 = idx*16)
    movsd   (%rax), %xmm2         # wr
    movsd   8(%rax), %xmm3        # wi

    test    %r15, %r15
    jz      .Lno_neg
    # negate wr, wi
    xorpd   %xmm4, %xmm4
    subsd   %xmm2, %xmm4
    movapd  %xmm4, %xmm2
    xorpd   %xmm4, %xmm4
    subsd   %xmm3, %xmm4
    movapd  %xmm4, %xmm3
.Lno_neg:

    # load x[j]: real at x + j*16, imag at x + j*16 + 8
    lea     (%r10,%r13,8), %rax
    lea     (%rax,%r13,8), %rax
    movsd   (%rax), %xmm4         # xr
    movsd   8(%rax), %xmm5        # xi

    # complex multiply: (xr*wr - xi*wi) + i*(xr*wi + xi*wr)
    movapd  %xmm4, %xmm6
    mulsd   %xmm2, %xmm6          # xmm6 = xr*wr
    movapd  %xmm5, %xmm7
    mulsd   %xmm3, %xmm7          # xmm7 = xi*wi
    subsd   %xmm7, %xmm6          # xmm6 = real part of product

    movapd  %xmm4, %xmm8
    mulsd   %xmm3, %xmm8          # xmm8 = xr*wi
    movapd  %xmm5, %xmm9
    mulsd   %xmm2, %xmm9          # xmm9 = xi*wr
    addsd   %xmm9, %xmm8          # xmm8 = imag part of product

    addsd   %xmm6, %xmm0          # accumulate real
    addsd   %xmm8, %xmm1          # accumulate imag

    inc     %r13
    jmp     .Lj_loop

.Lj_done:
    # store y[k]
    lea     (%r11,%r12,8), %rax
    lea     (%rax,%r12,8), %rax
    movsd   %xmm0, (%rax)
    movsd   %xmm1, 8(%rax)

    inc     %r12
    jmp     .Lk_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.Lspecial_n1:
    # n == 1: y[0] = x[0] * w(0), w(0) = 1 -> y[0] = x[0]
    movsd   (%r10), %xmm0
    movsd   8(%r10), %xmm1
    movsd   %xmm0, (%r11)
    movsd   %xmm1, 8(%r11)
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size fft, .-fft
