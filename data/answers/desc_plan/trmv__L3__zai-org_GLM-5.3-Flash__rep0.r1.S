# trmv - y = L * x, where L is an n x n lower-triangular double matrix
# (row-major, only j <= i valid), x is the source vector, y the output.
#
# void trmv(long n, const double *L, const double *x, double *y)
# System V AMD64: rdi = n, rsi = L, rdx = x, rcx = y
#
# Row i of L (elements j = 0..i) forms a dot product with x[0..i];
# the result goes to y[i].  Vector main part: 4 doubles/iteration (AVX),
# scalar tail for the 1..3 leftover elements in a SEPARATE register
# (xmm3), because VEX.128 ops on xmm0 would zero the upper half of ymm0
# and destroy the vector partial sums.

    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    push    %rbx                    # callee-saved: row index i
    push    %r13                    # callee-saved: n

    mov     %rdi, %r13              # r13 = n
    xor     %rbx, %rbx              # rbx = i = 0
    # rsi = L base, rdx = x base (unchanged), rcx = y write pointer

.Lrow:
    lea     1(%rbx), %r10           # r10 = m = i + 1 (elements in this row)

    # row base: r11 = L + i * n * 8  (byte offset 8*i*n)
    mov     %rbx, %rax
    imul    %r13, %rax              # rax = i * n
    lea     (%rsi,%rax,8), %r11

    mov     %r11, %r8               # r8 = running pointer into current L row
    mov     %rdx, %r9               # r9 = running pointer into x

    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator
    vxorpd  %xmm3, %xmm3, %xmm3     # scalar tail accumulator (own register!)

    # ---- vector main loop: floor(m / 4) iterations, 4 doubles each ----
    mov     %r10, %rax
    shr     $2, %rax                # k = m >> 2
    test    %rax, %rax
    jz      .Ltail                  # rows of length 1..3 skip vector loop

.Lvec:
    vmovupd (%r8), %ymm1            # L[i*n + j .. j+3]
    vmulpd  (%r9), %ymm1, %ymm2     # product with x[j .. j+3]
    vaddpd  %ymm2, %ymm0, %ymm0     # accumulate
    add     $32, %r8
    add     $32, %r9
    dec     %rax
    jnz     .Lvec

    # ---- scalar tail: (m & 3) elements, ends exactly at the diagonal ----
    # Accumulate into xmm3 only; touching xmm0 here would wipe the
    # vector partial sums in ymm0[127:64..255:128] (VEX.128 zeroing).
.Ltail:
    mov     %r10, %rax
    and     $3, %rax
    jz      .Lstore

.Ltailloop:
    vmovsd  (%r8), %xmm1            # L element (scalar)
    vmulsd  (%r9), %xmm1, %xmm1     # * x element
    vaddsd  %xmm1, %xmm3, %xmm3     # accumulate into xmm3
    add     $8, %r8
    add     $8, %r9
    dec     %rax
    jnz     .Ltailloop

    # ---- horizontal reduction: lanes of ymm0 -> scalar, plus tail ----
.Lstore:
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [s2 s3]
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = [s0+s2, s1+s3]
    vhaddpd %xmm0, %xmm0, %xmm0     # lane0 = full vector sum
    vaddsd  %xmm3, %xmm0, %xmm0     # add scalar tail terms
    vmovsd  %xmm0, (%rcx)           # y[i] = result
    add     $8, %rcx

    inc     %rbx
    cmp     %r13, %rbx
    jne     .Lrow

    pop     %r13
    pop     %rbx
    vzeroupper
    ret

    .size   trmv, .-trmv

    # Only SSE2/AVX instructions used; no AVX-512, no external calls.
    # All accesses are unaligned (vmovupd / vmovsd), which AVX permits.
