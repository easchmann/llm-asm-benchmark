# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y
        .text
        .globl  fft
        .type   fft, @function
fft:
        pushq   %rbx
        pushq   %r12

        # logn = bsf(n)   (n is a power of 2, n >= 1)
        bsfq    %rdi, %r8

        # ---- bit-reversed copy: y[rev(i)] = x[i] ----
        xorq    %r9, %r9                # i = 0
.Lcopy_loop:
        cmpq    %rdi, %r9
        jae     .Lcopy_done
        movq    %r9, %r10               # tmp = i
        xorq    %r11, %r11              # rev = 0
        movq    %r8, %rax               # bit counter
.Lrev_loop:
        testq   %rax, %rax
        jz      .Lrev_done
        movq    %r10, %rbx
        andq    $1, %rbx
        shlq    $1, %r11
        orq     %rbx, %r11
        shrq    $1, %r10
        decq    %rax
        jmp     .Lrev_loop
.Lrev_done:
        movq    %r9, %rbx
        shlq    $4, %rbx
        movupd  (%rdx,%rbx), %xmm0
        movq    %r11, %rbx
        shlq    $4, %rbx
        movupd  %xmm0, (%rcx,%rbx)
        incq    %r9
        jmp     .Lcopy_loop
.Lcopy_done:

        # ---- butterfly stages ----
        movq    %rdi, %r8
        shlq    $3, %r8                 # tw byte stride = (n/2)*16 = n*8
        movq    $2, %r9                 # len = 2
.Lstage_loop:
        cmpq    %rdi, %r9
        ja      .Ldone
        movq    %r9, %r10
        shrq    $1, %r10                # half = len/2
        movq    %r10, %r12
        shlq    $4, %r12                # half*16 bytes
        xorq    %r11, %r11              # start = 0
.Lblock_loop:
        cmpq    %rdi, %r11
        jae     .Lblock_done
        xorq    %rax, %rax              # k = 0
        xorq    %rdx, %rdx              # tw byte offset = 0
        movq    %r11, %rbx
        shlq    $4, %rbx
        addq    %rcx, %rbx              # p = &y[start]
.Lk_loop:
        cmpq    %r10, %rax
        jae     .Lk_done
        movsd   (%rsi,%rdx), %xmm0      # c = wr
        movsd   8(%rsi,%rdx), %xmm1     # d = wi
        movsd   (%rbx,%r12), %xmm2      # a = vr
        movsd   8(%rbx,%r12), %xmm3     # b = vi
        # re = a*c - b*d
        movapd  %xmm2, %xmm4
        mulsd   %xmm0, %xmm4
        movapd  %xmm3, %xmm5
        mulsd   %xmm1, %xmm5
        subsd   %xmm5, %xmm4
        # im = a*d + b*c
        movapd  %xmm2, %xmm6
        mulsd   %xmm1, %xmm6
        mulsd   %xmm0, %xmm3
        addsd   %xmm3, %xmm6
        # u
        movsd   (%rbx), %xmm0           # ur
        movsd   8(%rbx), %xmm1          # ui
        movapd  %xmm0, %xmm2
        addsd   %xmm4, %xmm2
        subsd   %xmm4, %xmm0
        movapd  %xmm1, %xmm3
        addsd   %xmm6, %xmm3
        subsd   %xmm6, %xmm1
        movsd   %xmm2, (%rbx)
        movsd   %xmm3, 8(%rbx)
        movsd   %xmm0, (%rbx,%r12)
        movsd   %xmm1, 8(%rbx,%r12)

        addq    %r8, %rdx
        addq    $16, %rbx
        incq    %rax
        jmp     .Lk_loop
.Lk_done:
        addq    %r9, %r11               # start += len
        jmp     .Lblock_loop
.Lblock_done:
        shlq    $1, %r9                 # len *= 2
        shrq    $1, %r8                 # tw stride /= 2
        jmp     .Lstage_loop

.Ldone:
        popq    %r12
        popq    %rbx
        ret
        .size   fft, .-fft
        .section .note.GNU-stack,"",@progbits
