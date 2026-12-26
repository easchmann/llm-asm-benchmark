# void axpy(long n, double a, const double *x, double *y)
#
#   for (i = 0; i < n; ++i) y[i] = a * x[i] + y[i];
#
# System V AMD64 ABI:
#   rdi = n (elements)      xmm0 = a      rsi = x      rdx = y
#
# The hot loop uses 256-bit AVX (movupd/mulpd/addpd are all plain AVX,
# no AVX2 integer ops and no FMA are needed, so the result is exactly the
# same as the scalar expression a*x[i] + y[i] -- two separate roundings).
# A 128-bit SSE2 path is used for small n (to avoid the CPUID cost) and as
# a fallback when the CPU / OS does not support AVX with YMM state.
# Tail elements are handled with 128-bit vector ops and scalar ops, so no
# masked/gathered accesses and no assumptions about n are needed.

        .text
        .globl  axpy
        .type   axpy,@function
        .p2align 5
axpy:
        pushq   %rbx                    # CPUID clobbers rbx -> preserve it

        # Tiny job: the CPUID test would cost more than the work itself,
        # so go straight to the SSE2 implementation (always available).
        cmpq    $32, %rdi
        jb      .Lsse2

        # ---- CPUID: is AVX available and does the OS save YMM state? ----
        pushq   %rdx                    # CPUID also clobbers rdx (= y)
        movl    $1, %eax
        cpuid
        andl    $0x18000000, %ecx       # OSXSAVE (bit 27) | AVX (bit 28)
        cmpl    $0x18000000, %ecx
        jne     .Lnoavx
        xorl    %ecx, %ecx
        xgetbv
        andl    $0x6, %eax              # XMM (bit 1) | YMM (bit 2) enabled
        cmpl    $0x6, %eax
        je      .Lavx_yes
.Lnoavx:
        popq    %rdx
        jmp     .Lsse2

.Lavx_yes:
        popq    %rdx

        # ================= AVX path (4 doubles / vector) =================
        .p2align 5
.Lavx:
        vbroadcastsd %xmm0, %ymm0       # ymm0 = [a a a a]
        movq    %rdi, %r11              # r11 = elements left

        .p2align 4
.Lavx_loop8:                            # 8 elements per iteration
        cmpq    $8, %r11
        jb      .Lavx_tail4
        vmovupd (%rsi), %ymm1
        vmovupd 32(%rsi), %ymm2
        vmovupd (%rdx), %ymm3
        vmovupd 32(%rdx), %ymm4
        vmulpd  %ymm0, %ymm1, %ymm1     # ymm1 = a * x[0..3]
        vmulpd  %ymm0, %ymm2, %ymm2     # ymm2 = a * x[4..7]
        vaddpd  %ymm3, %ymm1, %ymm1     # + y[0..3]
        vaddpd  %ymm4, %ymm2, %ymm2     # + y[4..7]
        vmovupd %ymm1, (%rdx)
        vmovupd %ymm2, 32(%rdx)
        addq    $64, %rsi
        addq    $64, %rdx
        subq    $8, %r11
        jmp     .Lavx_loop8

.Lavx_tail4:
        cmpq    $4, %r11
        jb      .Lavx_tail2
        vmovupd (%rsi), %ymm1
        vmovupd (%rdx), %ymm2
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%rdx)
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %r11

.Lavx_tail2:                            # 2 elements (128-bit, VEX form)
        cmpq    $2, %r11
        jb      .Lavx_tail1
        vmovupd (%rsi), %xmm1
        vmovupd (%rdx), %xmm2
        vmulpd  %xmm0, %xmm1, %xmm1
        vaddpd  %xmm2, %xmm1, %xmm1
        vmovupd %xmm1, (%rdx)
        addq    $16, %rsi
        addq    $16, %rdx
        subq    $2, %r11

.Lavx_tail1:                            # last element (scalar double)
        testq   %r11, %r11
        jz      .Lavx_done
        vmovsd  (%rsi), %xmm1
        vmovsd  (%rdx), %xmm2
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, (%rdx)

.Lavx_done:
        vzeroupper
        popq    %rbx
        ret

        # ================ SSE2 path (2 doubles / vector) =================
        .p2align 5
.Lsse2:
        unpcklpd %xmm0, %xmm0           # xmm0 = [a a]
        movq    %rdi, %r11              # r11 = elements left

        .p2align 4
.Lsse2_loop4:                           # 4 elements per iteration
        cmpq    $4, %r11
        jb      .Lsse2_tail2
        movupd  (%rsi), %xmm1
        movupd  16(%rsi), %xmm2
        movupd  (%rdx), %xmm3
        movupd  16(%rdx), %xmm4
        mulpd   %xmm0, %xmm1
        mulpd   %xmm0, %xmm2
        addpd   %xmm3, %xmm1
        addpd   %xmm4, %xmm2
        movupd  %xmm1, (%rdx)
        movupd  %xmm2, 16(%rdx)
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %r11
        jmp     .Lsse2_loop4

.Lsse2_tail2:
        cmpq    $2, %r11
        jb      .Lsse2_tail1
        movupd  (%rsi), %xmm1
        movupd  (%rdx), %xmm2
        mulpd   %xmm0, %xmm1
        addpd   %xmm2, %xmm1
        movupd  %xmm1, (%rdx)
        addq    $16, %rsi
        addq    $16, %rdx
        subq    $2, %r11

.Lsse2_tail1:
        testq   %r11, %r11
        jz      .Lsse2_done
        movsd   (%rsi), %xmm1
        movsd   (%rdx), %xmm2
        mulsd   %xmm0, %xmm1
        addsd   %xmm2, %xmm1
        movsd   %xmm1, (%rdx)

.Lsse2_done:
        popq    %rbx
        ret

        .size   axpy, .-axpy
        .section .note.GNU-stack,"",@progbits
