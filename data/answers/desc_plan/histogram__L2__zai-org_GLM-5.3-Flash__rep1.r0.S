# void histogram(long n, const long *data, long nbins, long *hist)
# SysV x86-64: rdi = n, rsi = data, rdx = nbins, rcx = hist
# Zeroes hist[0..nbins-1], then hist[data[i]]++ for i in 0..n-1.

    .text
    .globl histogram
    .p2align 4
histogram:
    # ---- Zero-fill phase ----
    # full = nbins >> 2  (32-byte chunks of 4 bins)
    # tail = nbins & 3   (0..3 remaining bins)
    mov     rax, rdx            # rax = nbins
    mov     r8, rax             # r8 = nbins (scratch)
    and     r8, 3               # r8 = tail
    shr     rax, 2              # rax = full

    vpxor   ymm0, ymm0, ymm0    # zero 256-bit vector
    mov     r10, rcx            # r10 = hist cursor
    test    rax, rax
    jz      .Ltail_fill

.Lfill_loop:
    vmovdqu [r10], ymm0
    add     r10, 32
    dec     rax
    jnz     .Lfill_loop

.Ltail_fill:
    # tail hand-picked stores: 2 bins -> 16 bytes, 1 bin -> 8 bytes
    test    r8, 2
    jz      .Lno16
    vmovdqu [r10], xmm0          # 16-byte (AVX-encoded SSE move)
    add     r10, 16
.Lno16:
    test    r8, 1
    jz      .Lno8
    xor     r9d, r9d
    mov     [r10], r9            # 8-byte zero store (last bin)
.Lno8:

    # ---- Counting phase (scalar) ----
    mov     rdi, rdi             # loop counter = n (already rdi)
    test    rdi, rdi
    jz      .Ldone
.Lcount_loop:
    mov     rdx, [rsi]           # rdx = data[i]  (0 <= rdx < nbins)
    inc     qword ptr [rcx + rdx*8]
    add     rsi, 8
    dec     rdi
    jnz     .Lcount_loop
.Ldone:
    vzeroupper
    ret
