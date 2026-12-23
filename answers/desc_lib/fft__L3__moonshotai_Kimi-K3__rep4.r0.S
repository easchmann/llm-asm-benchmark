# fft.S
#
# void fft(long n, const double *tw, const double *x, double *y)
#
#   rdi = n        (power of two, >= 1)
#   rsi = tw       (n/2 complex roots: tw[m] = exp(-2*pi*i*m/n))
#   rdx = x        (input : n complex, interleaved re/im)
#   rcx = y        (output: n complex, interleaved re/im)
#
# Iterative radix-2 decimation-in-time FFT:
#   1. y[rev(j)] = x[j]          (bit-reversed copy of the input)
#   2. for len = 2, 4, ..., n: Cooley-Tukey butterflies with
#      w = tw[k * (n/len)] for the k-th butterfly of a block.
#
# System V calling convention, GNU as, AT&T syntax. AVX (xmm) code.

    .text
    .globl  fft
    .type   fft, @function
    .p2align 4
fft:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # ------------------------------------------------------------
    # Bit-reversed copy: y[rev(j)] = x[j]
    #   rax = j,  r8 = rev(j),  r10 = read pointer into x
    # ------------------------------------------------------------
    xor     %eax, %eax              # j = 0
    xor     %r8d, %r8d              # rev = 0
    mov     %rdx, %r10              # xp = x
.Lcopy:
    vmovupd (%r10), %xmm0           # x[j] (re,im)
    mov     %r8, %r11
    shl     $4, %r11                # 16 bytes * rev
    vmovupd %xmm0, (%rcx,%r11)      # y[rev] = x[j]
    add     $16, %r10
    inc     %rax
    cmp     %rdi, %rax
    jae     .Lstages                # done all n elements
    # rev = reverse-increment: bit = n>>1;
    #   while (rev & bit) { rev ^= bit; bit >>= 1; } rev ^= bit;
    mov     %rdi, %rbx
    shr     $1, %rbx
.Lrev:
    test    %rbx, %r8
    jz      .Lrevdone
    xor     %rbx, %r8
    shr     $1, %rbx
    jmp     .Lrev
.Lrevdone:
    xor     %rbx, %r8
    jmp     .Lcopy

    # ------------------------------------------------------------
    # Butterfly stages.
    #   r12 = len         (block size in complex elements)
    #   r13 = half = len/2
    #   r14 = twiddle index step = n/len
    #   rbx = twiddle byte stride = 16*step
    #   r11 = 16*half
    #   rdx = end of y (y + 16n)
    #   r8  = "a" pointer (upper half of current butterfly block)
    #   r9  = k, r10 = twiddle pointer, rax = "b" pointer
    # ------------------------------------------------------------
.Lstages:
    vmovupd .Lnegmask(%rip), %xmm5  # [-0.0, +0.0]
    mov     $2, %r12                # len = 2
    mov     %rdi, %r14
    shr     $1, %r14                # step = n/2
    mov     %rdi, %rdx
    shl     $4, %rdx
    add     %rcx, %rdx              # yend
.Lstage:
    cmp     %rdi, %r12
    ja      .Ldone                  # while (len <= n)
    mov     %r12, %r13
    shr     $1, %r13                # half
    mov     %r13, %r11
    shl     $4, %r11                # 16*half bytes
    mov     %r14, %rbx
    shl     $4, %rbx                # tw stride in bytes
    mov     %rcx, %r8               # a = y
.Lblock:
    mov     %rsi, %r10              # twptr = tw
    xor     %r9d, %r9d              # k = 0
.Lk:
    lea     (%r8,%r11), %rax        # b = a + half
    vmovupd (%r8),  %xmm0           # u  = [ur, ui]
    vmovupd (%rax), %xmm1           # v  = [vr, vi]
    vmovupd (%r10), %xmm2           # w  = [wr, wi]
    vunpcklpd %xmm2, %xmm2, %xmm3   # [wr, wr]
    vunpckhpd %xmm2, %xmm2, %xmm2   # [wi, wi]
    vshufpd $1, %xmm1, %xmm1, %xmm4 # [vi, vr]
    vmulpd  %xmm3, %xmm1, %xmm1     # [vr*wr,  vi*wr]
    vmulpd  %xmm2, %xmm4, %xmm4     # [vi*wi,  vr*wi]
    vxorpd  %xmm5, %xmm4, %xmm4     # [-vi*wi, vr*wi]
    vaddpd  %xmm4, %xmm1, %xmm1     # v*w = [vr*wr-vi*wi, vi*wr+vr*wi]
    vaddpd  %xmm1, %xmm0, %xmm6     # u + v*w
    vsubpd  %xmm1, %xmm0, %xmm0     # u - v*w
    vmovupd %xmm6, (%r8)            # y[a] = u + v*w
    vmovupd %xmm0, (%rax)           # y[b] = u - v*w
    add     $16, %r8
    add     %rbx, %r10              # next twiddle: index += step
    inc     %r9
    cmp     %r13, %r9
    jb      .Lk                     # while (k < half)
    add     %r11, %r8               # next block
    cmp     %rdx, %r8
    jb      .Lblock                 # while (a < yend)
    add     %r12, %r12              # len *= 2
    shr     $1, %r14                # step /= 2
    jmp     .Lstage

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   fft, .-fft

    .section .rodata
    .p2align 4
.Lnegmask:
    .quad   0x8000000000000000      # -0.0  (negate low double)
    .quad   0x0000000000000000      # +0.0

    .section .note.GNU-stack,"",@progbits
