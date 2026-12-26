        .text
        .p2align 4

        .globl  fft
        .type   fft, @function
# void fft(long n, const double *tw, const double *x, double *y)
#
#   n  -> %rdi,  tw -> %rsi,  x -> %rdx,  y -> %rcx
#
#   x,y : n complex numbers, interleaved (2*n doubles each)
#   tw  : n/2 complex numbers, interleaved (n doubles; empty for n == 1)
#
#   w(m) = tw[m]              (0 <= m < n/2)
#   w(m) = -tw[m - n/2]       (n/2 <= m < n)      (w(0) = 1 when n == 1)
#   y[k] = sum_j x[j] * w(j*k mod n)
fft:
        # ---- n == 1 : y[0] = x[0] * 1 --------------------------------
        cmpq    $1, %rdi
        jne     .Lsetup
        vmovupd (%rdx), %xmm0           # x[0] = (xr, xi)
        vmovupd %xmm0, (%rcx)           # y[0] = x[0]
        vzeroupper
        ret

.Lsetup:
        # ---- save callee-saved registers, keep the arguments ---------
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15              # n
        movq    %rsi, %rbx              # tw
        movq    %rdx, %r12              # x
        movq    %rcx, %r13              # y (base)
        movq    %rcx, %rdx              # running y pointer (y + 16*k)

        # half = n/2,  halfm1 = half-1
        # (n is a power of two and >= 2 here, so half >= 1)
        movq    %r15, %r14
        shrq    %r14                    # r14 = half = n/2
        movq    %r14, %rsi
        decq    %rsi                    # rsi = halfm1 = half-1

        # r11 = 1 << (63 - log2(half))
        # (c & half) * r11 is exactly bit 63 when c >= half, else 0
        movq    %r14, %rax
        bsrq    %rax, %rax              # rax = log2(half)
        movl    $63, %ecx
        subl    %eax, %ecx              # cl = 63 - log2(half)
        movl    $1, %r11d
        shlq    %cl, %r11               # r11 = 1 << (63 - log2(half))

        xorl    %edi, %edi              # k = 0

        # ---- outer loop : for k = 0 .. n-1 ---------------------------
.Lk_loop:
        cmpq    %r15, %rdi              # k < n ?
        jae     .Ldone

        # inner loop setup: walk x, accumulate into %xmm0 = (re, im)
        movq    %r12, %rbp              # p = x
        leaq    (%r12, %r15, 8), %r9
        leaq    (%r9, %r15, 8), %r9     # xend = x + 16*n

        vxorpd  %xmm0, %xmm0, %xmm0     # sum = 0
        xorq    %r8, %r8                # c = 0  == (j*k) mod n for the current j

        # ---- inner loop : for j = 0 .. n-1 ---------------------------
.Lj_loop:
        cmpq    %r9, %rbp               # p < xend ?
        jae     .Lj_done

        movq    %r8, %rcx               # rcx = c  for this x[j]
        leaq    (%r8, %rdi), %r8        # c = c + k
        movq    %r8, %rax
        subq    %r15, %rax
        cmpq    %r15, %r8
        cmovae  %rax, %r8               # reduce modulo n  (for the next j)

        # ---- address of tw[m], m = c & halfm1 ------------------------
        movq    %rcx, %rax
        andq    %rsi, %rax              # m = c & (half-1)
        leaq    (%rbx, %rax, 8), %r10
        leaq    (%r10, %rax, 8), %r10  # r10 = &tw[m]  (16 bytes per complex)

        # ---- sign: set when c >= half, i.e. when (c & half) != 0 ----
        movq    %rcx, %rax
        andq    %r14, %rax              # 0 or half
        imulq   %r11, %rax              # 0 or 1 << 63
        vmovq   %rax, %xmm13
        vunpcklpd %xmm13, %xmm13, %xmm13  # [m, m]

        # ---- w = +/- tw[m] -----------------------------------------
        vmovupd (%r10), %xmm14          # [wr, wi]
        vxorpd  %xmm13, %xmm14, %xmm14  # apply the sign

        # ---- x = x[j] ----------------------------------------------
        vmovupd 0(%rbp), %xmm15         # [xr, xi]

        # ---- z = x * w = [xr*wr - xi*wi, xr*wi + xi*wr] -------------
        vmulpd    %xmm14, %xmm15, %xmm8  # p = [xr*wr, xi*wi]
        vpermilpd $1, %xmm14, %xmm12     # [wi, wr]
        vmulpd    %xmm12, %xmm15, %xmm9  # q = [xr*wi, xi*wr]
        vshufpd   $0, %xmm9, %xmm8, %xmm10   # [p0, q0]
        vshufpd   $3, %xmm9, %xmm8, %xmm11   # [p1, q1]
        vaddsubpd %xmm11, %xmm10, %xmm10     # [p0-p1, q0+q1]

        vaddpd    %xmm10, %xmm0, %xmm0   # sum += z   (in j order)

        addq    $16, %rbp
        jmp     .Lj_loop

.Lj_done:
        # ---- y[k] = sum --------------------------------------------
        vmovupd %xmm0, (%rdx)
        addq    $16, %rdx
        incq    %rdi
        jmp     .Lk_loop

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   fft, .-fft

        .section .note.GNU-stack,"",@progbits
