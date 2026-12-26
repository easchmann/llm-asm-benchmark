        .text
        .globl  fft
        .type   fft, @function
# void fft(long n, const double *tw, const double *x, double *y)
#   rdi = n, rsi = tw, rdx = x, rcx = y
fft:
        cmpq    $1, %rdi
        jne     .Lgeneral
        movupd  (%rdx), %xmm0
        movupd  %xmm0, (%rcx)
        ret

.Lgeneral:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rcx, %r11              # r11 = y

        # ---- bit-reversal permutation copy: y[rev(j)] = x[j] ----
        xorq    %r8, %r8                # j
        xorq    %r9, %r9                # rev(j)
.Lbr:
        movq    %r8, %rax
        shlq    $4, %rax
        movupd  (%rdx,%rax), %xmm0
        movq    %r9, %rax
        shlq    $4, %rax
        movupd  %xmm0, (%r11,%rax)

        # increment reversed counter
        movq    %rdi, %r10
        shrq    $1, %r10                # mask = n/2
.Linc:
        testq   %r10, %r9
        jz      .Lset
        xorq    %r10, %r9
        shrq    $1, %r10
        jnz     .Linc
.Lset:
        orq     %r10, %r9

        incq    %r8
        cmpq    %rdi, %r8
        jb      .Lbr

        # ---- butterfly stages ----
        movq    $2, %r8                 # len
.Llen:
        movq    %r8, %r9
        shrq    $1, %r9                 # half = len/2
        bsfq    %r8, %rcx               # log2(len)
        movq    %rdi, %r10
        shrq    %cl, %r10               # step = n/len
        shlq    $4, %r10                # step in bytes

        xorq    %r12, %r12              # i = 0
.Li:
        movq    %r12, %rax
        shlq    $4, %rax
        leaq    (%r11,%rax), %r13       # p = &y[i]
        movq    %r9, %rax
        shlq    $4, %rax
        leaq    (%r13,%rax), %r14       # q = &y[i+half]
        movq    %rsi, %r15              # twiddle pointer
        movq    %r9, %rbx               # counter = half
.Lk:
        movsd   (%r14), %xmm0           # vr
        movsd   8(%r14), %xmm1          # vi
        movsd   (%r15), %xmm2           # wr
        movsd   8(%r15), %xmm3          # wi

        movapd  %xmm0, %xmm4
        mulsd   %xmm2, %xmm4            # vr*wr
        movapd  %xmm1, %xmm5
        mulsd   %xmm3, %xmm5            # vi*wi
        subsd   %xmm5, %xmm4            # tr = vr*wr - vi*wi

        mulsd   %xmm3, %xmm0            # vr*wi
        mulsd   %xmm2, %xmm1            # vi*wr
        addsd   %xmm1, %xmm0            # ti = vr*wi + vi*wr

        unpcklpd %xmm0, %xmm4           # xmm4 = (tr, ti)

        movupd  (%r13), %xmm6           # u
        movapd  %xmm6, %xmm7
        addpd   %xmm4, %xmm6            # u + t
        subpd   %xmm4, %xmm7            # u - t
        movupd  %xmm6, (%r13)
        movupd  %xmm7, (%r14)

        addq    $16, %r13
        addq    $16, %r14
        addq    %r10, %r15
        decq    %rbx
        jnz     .Lk

        addq    %r8, %r12
        cmpq    %rdi, %r12
        jb      .Li

        shlq    $1, %r8
        cmpq    %rdi, %r8
        jbe     .Llen

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   fft, .-fft

        .section .note.GNU-stack,"",@progbits
