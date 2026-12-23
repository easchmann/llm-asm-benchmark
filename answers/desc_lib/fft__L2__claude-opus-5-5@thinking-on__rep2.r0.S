# void fft(long n, const double *tw, const double *x, double *y)
# Iterative radix-2 decimation-in-time FFT.
# System V AMD64 ABI: rdi = n, rsi = tw, rdx = x, rcx = y
#
# Step 1: copy x into y in bit-reversed index order.
# Step 2: run in-place radix-2 butterfly stages on y.

    .text
    .globl  fft
    .type   fft, @function
fft:
    # ---- Step 1: bit-reversal permutation copy x -> y ----
    bsr     %rdi, %r8               # r8 = log2(n); n >= 1, so this is defined
    xor     %r9, %r9                # j = 0
.Lbr_loop:
    cmp     %rdi, %r9
    jae     .Lbr_done
    mov     %r9, %r10               # tmp = j
    xor     %r11, %r11              # rev = 0
    mov     %r8, %rax               # count = log2(n)
.Lbr_inner:
    test    %rax, %rax
    jz      .Lbr_inner_done
    shl     $1, %r11                # rev <<= 1
    shr     $1, %r10                # low bit of tmp goes to CF
    adc     $0, %r11                # rev |= that bit
    dec     %rax
    jmp     .Lbr_inner
.Lbr_inner_done:
    mov     %r9, %rax
    shl     $4, %rax                # byte offset of x[j] (16 bytes per complex)
    movupd  (%rdx,%rax), %xmm0
    mov     %r11, %rax
    shl     $4, %rax                # byte offset of y[rev]
    movupd  %xmm0, (%rcx,%rax)
    inc     %r9
    jmp     .Lbr_loop
.Lbr_done:

    # ---- Step 2: butterfly stages ----
    # r8 = half (butterfly span), r9 = twiddle step = n / (2*half)
    mov     $1, %r8
    mov     %rdi, %r9
    shr     $1, %r9
.Lstage:
    cmp     %rdi, %r8
    jae     .Lret                   # finished when half >= n
    xor     %r10, %r10              # i = start of current group
.Lgroup:
    cmp     %rdi, %r10
    jae     .Lgroup_done
    xor     %r11, %r11              # k = 0
.Lk:
    cmp     %r8, %r11
    jae     .Lk_done

    # Twiddle w = tw[k*step] = (c, d)
    mov     %r11, %rax
    imul    %r9, %rax
    shl     $4, %rax
    movsd   (%rsi,%rax), %xmm0      # c
    movsd   8(%rsi,%rax), %xmm1     # d

    # p = &y[i+k], q = &y[i+k+half]
    lea     (%r10,%r11), %rax
    shl     $4, %rax
    lea     (%rcx,%rax), %rdx       # p (x pointer is no longer needed)
    mov     %r8, %rax
    shl     $4, %rax
    add     %rdx, %rax              # q

    # v = q * w, where q = (a, b)
    movsd   (%rax), %xmm2           # a
    movsd   8(%rax), %xmm3          # b
    movapd  %xmm2, %xmm4
    mulsd   %xmm0, %xmm4            # a*c
    movapd  %xmm3, %xmm5
    mulsd   %xmm1, %xmm5            # b*d
    subsd   %xmm5, %xmm4            # vr = a*c - b*d
    mulsd   %xmm1, %xmm2            # a*d
    mulsd   %xmm0, %xmm3            # b*c
    addsd   %xmm3, %xmm2            # vi = a*d + b*c

    # u = p; write p = u + v, q = u - v
    movsd   (%rdx), %xmm6           # ur
    movsd   8(%rdx), %xmm7          # ui
    movapd  %xmm6, %xmm8
    addsd   %xmm4, %xmm8
    movsd   %xmm8, (%rdx)           # ur + vr
    subsd   %xmm4, %xmm6
    movsd   %xmm6, (%rax)           # ur - vr
    movapd  %xmm7, %xmm9
    addsd   %xmm2, %xmm9
    movsd   %xmm9, 8(%rdx)          # ui + vi
    subsd   %xmm2, %xmm7
    movsd   %xmm7, 8(%rax)          # ui - vi

    inc     %r11
    jmp     .Lk
.Lk_done:
    lea     (%r10,%r8,2), %r10      # i += 2*half
    jmp     .Lgroup
.Lgroup_done:
    shl     $1, %r8                 # half *= 2
    shr     $1, %r9                 # step /= 2
    jmp     .Lstage
.Lret:
    ret
    .size   fft, .-fft

    .section .note.GNU-stack,"",@progbits
