# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y
        .text
        .globl  fft
        .type   fft, @function
fft:
        pushq   %rbx
        pushq   %r12

        # ---- bit-reversal copy: y[rev(i)] = x[i] ----
        bsfq    %rdi, %r8               # r8 = log2(n)
        xorl    %eax, %eax              # i = 0
.Lbr:
        cmpq    %rdi, %rax
        jae     .Lbrdone
        movq    %rax, %r9               # t = i
        xorl    %r10d, %r10d            # r = 0
        movq    %r8, %r11               # count = bits
        testq   %r11, %r11
        jz      .Lbrcopy
.Lbrloop:
        movq    %r9, %rbx
        andq    $1, %rbx
        shlq    $1, %r10
        orq     %rbx, %r10
        shrq    $1, %r9
        decq    %r11
        jnz     .Lbrloop
.Lbrcopy:
        movq    %rax, %rbx
        shlq    $4, %rbx
        movupd  (%rdx,%rbx), %xmm0
        shlq    $4, %r10
        movupd  %xmm0, (%rcx,%r10)
        incq    %rax
        jmp     .Lbr
.Lbrdone:

        # ---- butterfly stages ----
        movq    %rdi, %r12
        shlq    $4, %r12
        addq    %rcx, %r12              # r12 = y end pointer
        movq    $2, %r9                 # len = 2
        movq    %rdi, %r11
        shrq    $1, %r11
        shlq    $4, %r11                # r11 = twiddle stride in bytes = (n/len)*16
.Lstage:
        cmpq    %rdi, %r9
        ja      .Ldone
        movq    %r9, %r10
        shlq    $3, %r10                # r10 = half*16 bytes = len*8
        movq    %rcx, %r8               # block pointer
.Lblock:
        cmpq    %r12, %r8
        jae     .Lnextstage
        movq    %r8, %rax               # p = block start
        leaq    (%r8,%r10), %rbx        # inner end
        movq    %rsi, %rdx              # tw pointer
.Lbf:
        cmpq    %rbx, %rax
        jae     .Lblockdone
        movsd   (%rdx), %xmm0           # wr
        movsd   8(%rdx), %xmm1          # wi
        movsd   (%rax,%r10), %xmm2      # vr
        movsd   8(%rax,%r10), %xmm3     # vi
        movapd  %xmm2, %xmm4
        mulsd   %xmm0, %xmm4            # vr*wr
        movapd  %xmm3, %xmm5
        mulsd   %xmm1, %xmm5            # vi*wi
        subsd   %xmm5, %xmm4            # tr
        mulsd   %xmm1, %xmm2            # vr*wi
        mulsd   %xmm0, %xmm3            # vi*wr
        addsd   %xmm3, %xmm2            # ti
        movsd   (%rax), %xmm6           # ur
        movsd   8(%rax), %xmm7          # ui
        movapd  %xmm6, %xmm0
        addsd   %xmm4, %xmm0
        movsd   %xmm0, (%rax)
        subsd   %xmm4, %xmm6
        movsd   %xmm6, (%rax,%r10)
        movapd  %xmm7, %xmm1
        addsd   %xmm2, %xmm1
        movsd   %xmm1, 8(%rax)
        subsd   %xmm2, %xmm7
        movsd   %xmm7, 8(%rax,%r10)
        addq    $16, %rax
        addq    %r11, %rdx
        jmp     .Lbf
.Lblockdone:
        leaq    (%r8,%r10,2), %r8
        jmp     .Lblock
.Lnextstage:
        shlq    $1, %r9
        shrq    $1, %r11
        jmp     .Lstage
.Ldone:
        popq    %r12
        popq    %rbx
        ret
        .size   fft, .-fft

        .section .note.GNU-stack,"",@progbits
