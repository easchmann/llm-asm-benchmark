# fft.S -- iterative radix-2 Cooley-Tukey FFT (decimation in time).
# GNU assembler, AT&T syntax, x86-64 System V, Linux.
#
# void fft(long n, const double *tw, const double *x, double *y)
#   rdi = n, rsi = tw, rdx = x, rcx = y
#
# y[k] = sum_{j=0}^{n-1} x[j] * e^(-2*pi*i*j*k/n)
# tw[m] = e^(-2*pi*i*m/n), m = 0 .. n/2-1 (none when n == 1)
#
# Algorithm:
#   1. copy x into y with bit-reversed indices (bit-reversed counter technique)
#   2. in-place DIT butterflies, stage size len = 2, 4, ..., n;
#      stage of size len uses twiddle tw[k*(n/len)] for k = 0..len/2-1.
#
# Allowed instructions: SSE2/AVX/AVX2 (no AVX-512, no calls).

    .text
    .globl  fft
    .type   fft, @function

fft:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbp              # rbp = n
    mov     %rsi, %r13              # r13 = tw
    mov     %rcx, %r12              # r12 = y

    cmp     $2, %rbp
    je      .Ln2
    ja      .Lgo

    # ---------------- n == 1 : y[0] = x[0] ----------------
    movsd   (%rdx), %xmm0
    movsd   %xmm0, (%r12)
    movsd   8(%rdx), %xmm0
    movsd   %xmm0, 8(%r12)
    jmp     .Lret

    # ---------------- n == 2 : y[0] = x[0]+x[1], y[1] = x[0]-x[1] ------
.Ln2:
    movsd   (%rdx), %xmm0           # x0.re
    movsd   16(%rdx), %xmm1         # x1.re
    movapd  %xmm0, %xmm2
    subsd   %xmm1, %xmm2            # re: x0 - x1
    addsd   %xmm1, %xmm0            # re: x0 + x1
    movsd   8(%rdx), %xmm3          # x0.im
    movsd   24(%rdx), %xmm4         # x1.im
    movapd  %xmm3, %xmm5
    subsd   %xmm4, %xmm5            # im: x0 - x1
    addsd   %xmm4, %xmm3            # im: x0 + x1
    movsd   %xmm0, (%r12)
    movsd   %xmm3, 8(%r12)
    movsd   %xmm2, 16(%r12)
    movsd   %xmm5, 24(%r12)
    jmp     .Lret

    # ---------------- n >= 4 ----------------
.Lgo:
    mov     %rbp, %r15
    shl     $4, %r15                # r15 = 16*n : total bytes of y

    # ---- bit-reversed copy : y[bitrev(j)] = x[j] ----
    # rdx = x, r12 = y; r10 = 16*j, r11 = 16*bitrev(j)
    # bit-reversed counter increment (byte units): carry starts at 16*(n/2) = 8n
    xor     %r10d, %r10d
    xor     %r11d, %r11d
    mov     %rbp, %rbx
    shl     $3, %rbx                # rbx = 8n : initial carry
.Lcopy:
    vmovups (%rdx,%r10), %xmm0
    vmovups %xmm0, (%r12,%r11)
    add     $16, %r10
    mov     %rbx, %rax
.Linc:                              # r = bitrev counter increment
    test    %rax, %r11
    jz      .Lsetbit
    xor     %rax, %r11
    shr     %rax
    jmp     .Linc
.Lsetbit:
    or      %rax, %r11
    cmp     %r15, %r10
    jb      .Lcopy

    # ---- butterfly stages ----
    mov     %rbp, %rbx
    shr     $1, %rbx                # rbx = stride = n/2 (twiddle index step);
                                    # at stage len it equals n/len = block count
    mov     $2, %r14d               # r14 = len = 2
.Lstages:
    cmp     $2, %r14
    jne     .Lgen

    # ---- stage len == 2 : twiddle is 1 ----
    # for each even i:  y[i] <- y[i]+y[i+1] ;  y[i+1] <- y[i]-y[i+1]
    xor     %ecx, %ecx
.Lst1:
    vmovups (%r12,%rcx), %xmm0        # a
    vmovups 16(%r12,%rcx), %xmm1      # b
    vaddpd  %xmm1, %xmm0, %xmm2       # a + b
    vsubpd  %xmm1, %xmm0, %xmm3       # a - b
    vmovups %xmm2, (%r12,%rcx)
    vmovups %xmm3, 16(%r12,%rcx)
    add     $32, %rcx
    cmp     %r15, %rcx
    jb      .Lst1
    jmp     .Lnext

    # ---- general stage : len >= 4, vectorized over k-pairs ----
    # lanes 0,1 : complex i+k     with twiddle tw[k*stride]
    # lanes 2,3 : complex i+k+1   with twiddle tw[(k+1)*stride]
    # i runs over block starts 0, len, 2*len, ... < n
.Lgen:
    mov     %r14, %rax
    shr     $1, %rax
    mov     %rax, %r8               # r8  = half = len/2 (complexes)
    shl     $4, %rax
    mov     %rax, %r11              # r11 = half in bytes (a/b offset distance)
    mov     %r14, %rsi
    shl     $4, %rsi                # rsi = len in bytes (block step)
    mov     %rbx, %r9
    shl     $4, %r9                 # r9  = 16*stride (byte distance of w indices)
    xor     %edx, %edx              # rdx = k (complex units), steps by 2
    xor     %ecx, %ecx              # rcx = 16*k*stride : byte offset of w_k
.Lk:
    vmovupd (%r13,%rcx), %xmm0        # w_k
    lea     (%rcx,%r9), %rax
    vmovupd (%r13,%rax), %xmm1        # w_{k+1}
    vinsertf128 $1, %xmm1, %ymm0, %ymm0   # [w_k | w_{k+1}]
    vpermilpd $0, %ymm0, %ymm1        # ymm1 = wre  (real parts duplicated)
    vpermilpd $15, %ymm0, %ymm2       # ymm2 = wim  (imag parts duplicated)
    mov     %rdx, %r10
    shl     $4, %r10                  # r10 = 16*k : first a-offset of this k
    mov     %rbx, %rdi                # rdi = block count = n/len
.Lblk:                              # loop over blocks: i = 0, len, 2*len, ...
    vmovupd (%r12,%r10), %ymm3        # a = y[i+k],   y[i+k+1]
    lea     (%r10,%r11), %rax
    vmovupd (%r12,%rax), %ymm4        # b = y[i+k+h], y[i+k+h+1]
    vpermilpd $5, %ymm4, %ymm6        # [b.im, b.re, b.im, b.re]
    vmulpd  %ymm4, %ymm1, %ymm7       # p1 = wre * b          (wr*br, wr*bi)
    vmulpd  %ymm6, %ymm2, %ymm8       # p2 = wim * b_swap     (wi*bi, wi*br)
    vaddsubpd %ymm8, %ymm7, %ymm7     # t  = w * b            (wr*br-wi*bi, wr*bi+wi*br)
    vaddpd  %ymm3, %ymm7, %ymm9       # a + t
    vsubpd  %ymm3, %ymm7, %ymm10      # a - t
    vmovups %xmm9, (%r12,%r10)        # y[i+k]        <- a + t
    vextractf128 $1, %ymm9, %xmm0
    vmovups %xmm0, 16(%r12,%r10)      # y[i+k+1]      <- a + t
    vmovups %xmm10, (%r12,%rax)       # y[i+k+half]   <- a - t
    vextractf128 $1, %ymm10, %xmm0
    vmovups %xmm0, 16(%r12,%rax)      # y[i+k+half+1] <- a - t
    add     %rsi, %r10
    dec     %rdi
    jnz     .Lblk
    add     %r9, %rcx
    add     %r9, %rcx                 # next k-pair: w offset += 32*stride
    add     $2, %rdx
    cmp     %r8, %rdx
    jb      .Lk
.Lnext:
    add     %r14, %r14                # len *= 2
    shr     $1, %rbx                  # stride /= 2
    cmp     %rbp, %r14
    jbe     .Lstages

.Lret:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   fft, .-fft

    .section .note.GNU-stack,"",@progbits
