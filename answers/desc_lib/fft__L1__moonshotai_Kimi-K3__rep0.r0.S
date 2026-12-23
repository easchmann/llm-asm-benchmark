# void fft(long n, const double *tw, const double *x, double *y)
#
# Radix-2 decimation-in-time FFT.  Complex values are stored as
# interleaved (re, im) double pairs.
#
# The work is done by an internal recursive routine:
#   fft_rec(rdi = n, rsi = stride s, rdx = tw, rcx = x, r8 = y)
# which computes the n-point DFT of the strided sequence
#   x[0], x[s], x[2s], ..., x[(n-1)*s]
# into the contiguous output y[0..n), using tw[j*s] as the twiddle
# factor w_n^j (j < n/2) at this level.

    .text
    .p2align 4
    .globl  fft
    .type   fft, @function
fft:
    # rearrange arguments for fft_rec and set stride = 1
    mov     %rcx, %r8               # y
    mov     %rdx, %rcx              # x
    mov     %rsi, %rdx              # tw
    mov     $1, %esi                # stride = 1
    sub     $8, %rsp                # keep 16-byte call alignment
    call    fft_rec
    add     $8, %rsp
    vzeroupper
    ret
    .size   fft, .-fft

    .p2align 4
    .type   fft_rec, @function
fft_rec:
    cmp     $1, %rdi
    jne     .Lsplit
    # n == 1: y[0] = x[0]
    vmovupd (%rcx), %xmm0
    vmovupd %xmm0, (%r8)
    ret

.Lsplit:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    mov     %rdi, %rbx              # rbx = n
    mov     %rsi, %r12              # r12 = stride s
    mov     %rdx, %r13              # r13 = tw
    mov     %rcx, %r14              # r14 = x
    mov     %r8,  %r15              # r15 = y

    # fft_rec(m = n/2, 2s, tw, x, y)         -> DFT of even samples
    shr     $1, %rdi                # n = m
    add     %rsi, %rsi              # stride = 2s
    call    fft_rec

    # fft_rec(m, 2s, tw, x + 2s, y + 2m)     -> DFT of odd samples
    mov     %rbx, %rdi
    shr     $1, %rdi                # m
    mov     %r12, %rsi
    add     %rsi, %rsi              # 2s
    mov     %r13, %rdx
    mov     %r14, %rcx
    lea     (%rcx,%rsi,8), %rcx     # x + 2s doubles (first odd sample)
    mov     %r15, %r8
    lea     (%r8,%rdi,8), %r8
    lea     (%r8,%rdi,8), %r8       # y + 2m doubles
    call    fft_rec

    # Combine: for k in 0 .. m-1, with t = tw[k*s]:
    #   y[k]   = E + t*O
    #   y[k+m] = E - t*O        (E = y[k], O = y[k+m])
    mov     %rbx, %rdi
    shr     $1, %rdi                # m
    mov     %r12, %rax
    shl     $4, %rax                # twiddle byte step = 16*s
    mov     %r15, %rcx              # &E = y + 16*k
    mov     %r15, %r8
    lea     (%r8,%rdi,8), %r8
    lea     (%r8,%rdi,8), %r8       # &O = y + 16*(k+m)
    mov     %r13, %rdx              # &t = tw + 16*k*s

    mov     %rdi, %r9
    shr     $1, %r9                 # m/2 AVX iterations (2 butterflies each)
    jz      .Ltailtest

    .p2align 4
.Lvloop:
    vmovupd (%rdx), %xmm5
    vinsertf128 $1, (%rdx,%rax), %ymm5, %ymm5   # [t0re t0im | t1re t1im]
    vpermilpd $0x0, %ymm5, %ymm6                # [t0re t0re | t1re t1re]
    vpermilpd $0xF, %ymm5, %ymm7                # [t0im t0im | t1im t1im]
    vmovupd (%r8), %ymm4                        # [O0re O0im | O1re O1im]
    vpermilpd $0x5, %ymm4, %ymm5                # [O0im O0re | O1im O1re]
    vmulpd  %ymm4, %ymm6, %ymm6                 # t.re * O
    vmulpd  %ymm5, %ymm7, %ymm7                 # t.im * swap(O)
    vaddsubpd %ymm7, %ymm6, %ymm6               # t*O: re = a-c, im = b+d
    vmovupd (%rcx), %ymm3                       # E
    vaddpd  %ymm6, %ymm3, %ymm5                 # E + t*O
    vsubpd  %ymm6, %ymm3, %ymm4                 # E - t*O
    vmovupd %ymm5, (%rcx)
    vmovupd %ymm4, (%r8)
    add     $32, %rcx
    add     $32, %r8
    lea     (%rdx,%rax,2), %rdx                 # advance twiddle by 2*s
    dec     %r9
    jnz     .Lvloop

.Ltailtest:
    # m is a power of two, so a leftover single butterfly occurs
    # only when m == 1.
    test    $1, %rdi
    jz      .Lout
    vmovsd  (%rdx), %xmm4           # t.re
    vmovsd  8(%rdx), %xmm5          # t.im
    vmovsd  (%r8), %xmm6            # O.re
    vmovsd  8(%r8), %xmm7           # O.im
    vmulsd  %xmm6, %xmm4, %xmm8     # t.re*O.re
    vmulsd  %xmm7, %xmm5, %xmm9     # t.im*O.im
    vsubsd  %xmm9, %xmm8, %xmm8     # (tO).re
    vmulsd  %xmm7, %xmm4, %xmm10    # t.re*O.im
    vmulsd  %xmm6, %xmm5, %xmm11    # t.im*O.re
    vaddsd  %xmm11, %xmm10, %xmm10  # (tO).im
    vmovsd  (%rcx), %xmm0           # E.re
    vmovsd  8(%rcx), %xmm1          # E.im
    vaddsd  %xmm8, %xmm0, %xmm2
    vaddsd  %xmm10, %xmm1, %xmm3
    vmovsd  %xmm2, (%rcx)
    vmovsd  %xmm3, 8(%rcx)
    vsubsd  %xmm8, %xmm0, %xmm0
    vsubsd  %xmm10, %xmm1, %xmm1
    vmovsd  %xmm0, (%r8)
    vmovsd  %xmm1, 8(%r8)

.Lout:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   fft_rec, .-fft_rec

    .section .note.GNU-stack,"",@progbits
