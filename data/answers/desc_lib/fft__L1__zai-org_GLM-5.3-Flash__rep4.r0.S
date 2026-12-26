# fft - naive DFT: y[k] = sum_{j=0}^{n-1} x[j] * w(j*k mod n)
# where w(m) = tw[m] for 0 <= m < n/2, and -tw[m - n/2] for n/2 <= m < n.
#
# void fft(long n, const double *tw, const double *x, double *y)
#   rdi = n, rsi = tw, rdx = x, rcx = y
#
# Complex multiply: (a+bi)(c+di) = (a*c - b*d) + i(a*d + b*c)
#
# Register usage:
#   rdi = n (constant)          rax = x base pointer (constant)
#   rsi = tw base pointer       r8  = n/2 (half)
#   rcx = y write pointer       r9  = current twiddle index m (0..n-1)
#   rdx = x read pointer        r10 = k counter
#   r11 = temp index            r12 = j counter
#   r13 = temp pointer
#   xmm0 = a (Re x), xmm1 = b (Im x)
#   xmm2 = c, xmm3 = d (twiddle, possibly negated), xmm6/xmm7 = scratch
#   xmm4 = accumulator real part, xmm5 = accumulator imaginary part

    .text
    .globl fft
    .p2align 4
fft:
    # Fast path for n == 1: w(0) = 1, so y[0] = x[0]
    cmp     $1, %rdi
    jne     .Lgeneral
    movsd   (%rdx), %xmm0
    movsd   8(%rdx), %xmm1
    movsd   %xmm0, (%rcx)
    movsd   %xmm1, 8(%rcx)
    ret

.Lgeneral:
    push    %r12
    push    %r13
    mov     %rdx, %rax          # save base of x for resetting each k
    mov     %rdi, %r8
    shr     $1, %r8             # r8 = half = n/2
    xor     %r10, %r10          # k = 0

    .p2align 4
.Louter:                        # ---- loop over k ----
    xor     %r9, %r9            # m = 0   (twiddle index j*k mod n)
    xor     %r12, %r12          # j = 0
    mov     %rax, %rdx          # restart x pointer
    pxor    %xmm4, %xmm4        # accumulate real part
    pxor    %xmm5, %xmm5        # accumulate imaginary part

    .p2align 4
.Linner:                        # ---- loop over j ----
    movsd   (%rdx), %xmm0       # a = Re x[j]
    movsd   8(%rdx), %xmm1      # b = Im x[j]
    add     $16, %rdx           # advance x pointer

    mov     %r9, %r11           # r11 = m (index into conceptual w array)
    cmp     %r8, %r9
    jae     .Lneg               # m >= n/2 -> w = -tw[m - n/2]

    # w(m) = tw[m], m < n/2
    shl     $1, %r11            # r11 = 2*m  (complex stride = 16 bytes -> 8*2m)
    lea     (%rsi,%r11,8), %r13
    movsd   (%r13), %xmm2       # c = Re tw[m]
    movsd   8(%r13), %xmm3      # d = Im tw[m]
    jmp     .Lmul

.Lneg:
    sub     %r8, %r11           # r11 = m - n/2
    shl     $1, %r11
    lea     (%rsi,%r11,8), %r13
    movsd   (%r13), %xmm2       # c = Re tw[m - n/2]
    movsd   8(%r13), %xmm3      # d = Im tw[m - n/2]
    xorpd   .Lnegmask(%rip), %xmm2   # negate c
    xorpd   .Lnegmask(%rip), %xmm3   # negate d

.Lmul:
    # (a+bi)*(c+di): real = a*c - b*d, imag = a*d + b*c
    movapd  %xmm2, %xmm7        # copy of c
    movapd  %xmm3, %xmm6        # copy of d
    mulsd   %xmm0, %xmm2        # xmm2 = a*c
    mulsd   %xmm0, %xmm3        # xmm3 = a*d
    mulsd   %xmm1, %xmm6        # xmm6 = b*d
    mulsd   %xmm1, %xmm7        # xmm7 = b*c
    subsd   %xmm6, %xmm2        # xmm2 = a*c - b*d   (real part of product)
    addsd   %xmm7, %xmm3        # xmm3 = a*d + b*c   (imag part of product)
    addsd   %xmm2, %xmm4        # accumulate real
    addsd   %xmm3, %xmm5        # accumulate imag

    # advance twiddle index m = (m + k) mod n
    add     %r10, %r9
    cmp     %rdi, %r9
    jb      1f
    sub     %rdi, %r9
1:
    inc     %r12
    cmp     %rdi, %r12          # j loop runs n times
    jb      .Linner

    # ---- end of j loop: store y[k] ----
    movsd   %xmm4, (%rcx)
    movsd   %xmm5, 8(%rcx)
    add     $16, %rcx

    inc     %r10
    cmp     %rdi, %r10          # k loop runs n times
    jb      .Louter

    pop     %r13
    pop     %r12
    ret

    .section .rodata
    .align  16
.Lnegmask:
    .quad 0x8000000000000000    # -0.0 (sign bit set)
    .quad 0x8000000000000000    # -0.0
