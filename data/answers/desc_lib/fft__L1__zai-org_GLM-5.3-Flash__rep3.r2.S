# void fft(long n, const double *tw, const double *x, double *y)
#
# Direct summation DFT:
#   w(m) = tw[m]                for 0 <= m < n/2
#   w(m) = -tw[m - n/2]         for n/2 <= m < n
#   y[k] = sum_j x[j] * w(j*k mod n)
#
# n is a power of two, so (j*k mod n) = (j*k) & (n-1) and
# (m - n/2) = m & (n/2 - 1) for m >= n/2.  Thus the twiddle value always
# lives at tw[m & (n/2 - 1)], negated when bit log2(n)-1 of m is set.
#
# Sign handling: mask m with exactly n/2 (result is 0 or n/2 since
# 0 <= m < n), then shift left by 64 - log2(n) so it becomes exactly
# 0 or 1<<63.  The mask must be precisely 0x8000000000000000 in both
# lanes because vxorpd XORs all bits.
#
# Per element a 128-bit complex multiply is done with the AVX idiom:
#   p = x * (wr,wr)            -> (xr*wr, xi*wr)
#   q = x * (wi,wi), swapped   -> (xi*wi, xr*wi)
#   d = addsubpd(p, q)         -> (xr*wr - xi*wi, xi*wr + xr*wi)

    .text
    .globl  fft
    .type   fft, @function
    .p2align 4
fft:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # ---- trivial case n == 1 : y[0] = x[0] (w(0) = 1, no tw table) ----
    cmp     $1, %rdi
    jne     .Lsetup
    movupd  (%rdx), %xmm0
    movupd  %xmm0, (%rcx)
    jmp     .Ldone

.Lsetup:
    # register map:
    #   r8  = n
    #   r9  = n-1            (mask for j*k mod n)
    #   r10 = n/2 - 1        (mask for index into tw)
    #   rdi = n/2            (mask for the sign bit of the twiddle)
    #   rcx = 64 - log2(n)   (shift that turns n/2 into 1<<63)
    #   r11 = tw base
    #   r12 = k (0 .. n-1)
    #   rbp = y write pointer (advances 16 bytes per k)
    #   rbx = x read pointer  (reset to x for each k)
    #   rax = m = (j*k) mod n
    #   r13 = j loop counter
    #   r14, r15 = scratch
    mov     %rsi, %r11              # tw
    mov     %rcx, %rbp              # y
    mov     %rdi, %r8               # n
    bsf     %r8, %rcx               # log2(n)
    neg     %rcx
    add     $64, %rcx               # 64 - log2(n)
    mov     %rdi, %r9
    dec     %r9                     # n-1
    mov     %rdi, %r10
    shr     $1, %r10                # n/2
    mov     %r10, %rdi              # rdi = n/2 (kept for the sign mask)
    dec     %r10                    # n/2 - 1
    xor     %r12d, %r12d            # k = 0

    .p2align 4
.Louter:                            # ---- for each k ----
    xor     %eax, %eax              # m = 0   (w(0*k) for j = 0)
    mov     %rdx, %rbx              # x pointer reset
    vxorpd  %xmm7, %xmm7, %xmm7     # accumulator = 0
    mov     %r8, %r13               # j = n

    .p2align 4
.Linner:                            # ---- for each j ----
    # table offset: 16 * (m & (n/2 - 1))
    mov     %rax, %r15
    and     %r10, %r15              # index into tw
    shl     $4, %r15                # byte offset

    # sign mask: exactly 0 or 1<<63, from bit log2(n)-1 of m.
    # m < n, so (m & (n/2)) is 0 or exactly n/2.
    mov     %rax, %r14
    and     %rdi, %r14              # 0 or n/2      (exact)
    shl     %cl, %r14               # 0 or 1<<63    (exact)

    vmovupd (%r11,%r15), %xmm2      # (tw.re, tw.im)
    movq    %r14, %xmm6
    vpermilpd $0, %xmm6, %xmm6      # duplicate sign into both lanes
    vxorpd  %xmm6, %xmm2, %xmm2     # apply +1 / -1 (xor sign bits of both parts)

    vpermilpd $0, %xmm2, %xmm3      # (wr, wr)   both lanes = elem 0
    vpermilpd $3, %xmm2, %xmm4      # (wi, wi)   both lanes = elem 1

    vmovupd (%rbx), %xmm0           # (xr, xi)

    vmulpd  %xmm3, %xmm0, %xmm5     # (xr*wr, xi*wr)
    vmulpd  %xmm4, %xmm0, %xmm6     # (xr*wi, xi*wi)
    vpermilpd $1, %xmm6, %xmm6      # (xi*wi, xr*wi)

    vaddsubpd %xmm6, %xmm5, %xmm5   # (xr*wr - xi*wi, xi*wr + xr*wi)
    vaddpd  %xmm5, %xmm7, %xmm7     # acc += d

    add     $16, %rbx               # next x
    add     %r12, %rax              # m += k
    and     %r9, %rax               # m = (j*k) mod n   (n is a power of two)
    dec     %r13
    jnz     .Linner

    vmovupd %xmm7, (%rbp)           # y[k] = acc
    add     $16, %rbp
    inc     %r12
    cmp     %r8, %r12
    jb      .Louter

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   fft, .-fft
```

The two bugs fixed were:

1. **Sign mask**: the old code computed `r14 = (m & (n/2 - 1)) + 1`, which drops the "is m >= n/2" bit entirely and produced a garbage mask with low bits set, corrupting the twiddle values (hence the NaN/inf errors). It now computes `r14 = m & (n/2)`, which — since `0 <= m < n` with `n` a power of two — is exactly `0` or `n/2`, and `shl (64 - log2 n)` turns that into exactly `0` or `1<<63`.

2. **`(wi, wi)` broadcast**: `vpermilpd $1` swaps the two lanes, giving `(wi, wr)`, not a broadcast of the imaginary part. `vpermilpd $3` selects element 1 into both lanes, giving the intended `(wi, wi)`.
