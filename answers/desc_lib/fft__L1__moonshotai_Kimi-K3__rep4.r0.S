    .text
    .p2align 4
    .globl fft
    .type fft, @function
# void fft(long n, const double *tw, const double *x, double *y)
#   rdi = n, rsi = tw, rdx = x, rcx = y
# Iterative radix-2 decimation-in-time FFT.
# Twiddle for stage "len", index j is w(j*n/len) = tw[j*(n/len)]
# (valid because j < len/2 implies j*n/len < n/2).
fft:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # ---------------- bit-reversed copy: y[rev(j)] = x[j] ----------------
    bsrq    %rdi, %r8           # r8 = log2(n)
    xorq    %r9, %r9            # j = 0
.Lcopy:
    xorq    %rax, %rax          # rev = 0
    movq    %r9, %r10           # t = j
    movq    %r8, %r11           # cnt = log2(n)
    testq   %r11, %r11
    jz      .Lrev_done
.Lrev:
    shrq    $1, %r10            # CF = t & 1, t >>= 1
    rclq    $1, %rax            # rev = (rev << 1) | CF
    decq    %r11
    jnz     .Lrev
.Lrev_done:
    movq    %r9, %r10
    shlq    $4, %r10            # 16*j      (byte offset of x[j])
    movq    %rax, %r11
    shlq    $4, %r11            # 16*rev(j) (byte offset of y[rev(j)])
    movupd  (%rdx,%r10), %xmm0
    movupd  %xmm0, (%rcx,%r11)
    incq    %r9
    cmpq    %rdi, %r9
    jb      .Lcopy

    # ---------------- FFT stages over y ----------------
    movq    $2, %r8             # len = 2
    movq    %rdi, %r10
    shrq    $1, %r10            # step = n/2 (twiddle index stride)
.Lstage:
    cmpq    %rdi, %r8
    ja      .Ldone              # while (len <= n)
    movq    %r8, %r9
    shrq    $1, %r9             # half = len/2
    movq    %r9, %r12
    shlq    $4, %r12            # half*16 (byte distance to second half)
    movq    %r10, %r14
    shlq    $4, %r14            # step*16 (twiddle byte stride)
    xorq    %r11, %r11          # i = 0
.Lblock:
    cmpq    %rdi, %r11
    jae     .Lnext_stage
    xorq    %rax, %rax          # j = 0
    xorq    %rbx, %rbx          # twiddle byte offset = j*step*16
.Ljloop:
    cmpq    %r9, %rax
    jae     .Lnext_block
    leaq    (%r11,%rax), %rdx
    shlq    $4, %rdx            # (i+j)*16
    leaq    (%rcx,%rdx), %r13   # p = &y[i+j];  p+r12 = &y[i+j+half]

    movsd   (%rsi,%rbx), %xmm1  # wr
    movsd   8(%rsi,%rbx), %xmm2 # wi
    movsd   (%r13,%r12), %xmm3  # br
    movsd   8(%r13,%r12), %xmm4 # bi

    # v = b * w
    movapd  %xmm3, %xmm5
    mulsd   %xmm1, %xmm5        # br*wr
    movapd  %xmm4, %xmm6
    mulsd   %xmm2, %xmm6        # bi*wi
    subsd   %xmm6, %xmm5        # vr = br*wr - bi*wi
    movapd  %xmm3, %xmm6
    mulsd   %xmm2, %xmm6        # br*wi
    movapd  %xmm4, %xmm7
    mulsd   %xmm1, %xmm7        # bi*wr
    addsd   %xmm7, %xmm6        # vi = br*wi + bi*wr

    # u = y[i+j]
    movsd   (%r13), %xmm0       # ur
    movsd   8(%r13), %xmm1      # ui

    # y[i+j] = u + v
    movapd  %xmm0, %xmm2
    addsd   %xmm5, %xmm2
    movsd   %xmm2, (%r13)
    movapd  %xmm1, %xmm2
    addsd   %xmm6, %xmm2
    movsd   %xmm2, 8(%r13)

    # y[i+j+half] = u - v
    subsd   %xmm5, %xmm0
    movsd   %xmm0, (%r13,%r12)
    subsd   %xmm6, %xmm1
    movsd   %xmm1, 8(%r13,%r12)

    incq    %rax
    addq    %r14, %rbx
    jmp     .Ljloop
.Lnext_block:
    addq    %r8, %r11           # i += len
    jmp     .Lblock
.Lnext_stage:
    shlq    $1, %r8             # len *= 2
    shrq    $1, %r10            # step /= 2
    jmp     .Lstage
.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    retq
    .size fft, .-fft
    .section .note.GNU-stack,"",@progbits
