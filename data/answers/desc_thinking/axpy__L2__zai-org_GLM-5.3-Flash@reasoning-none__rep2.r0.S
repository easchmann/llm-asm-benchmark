# ============================================================================
# void axpy(long n, double a, const double *x, double *y)
#
#     y[i] = a * x[i] + y[i]      (i = 0 .. n-1)
#
# GNU assembler / AT&T syntax / x86-64 Linux / System V AMD64 ABI
#
#   Incoming registers:  %rdi = n,  %xmm0 = a,  %rsi = x,  %rdx = y
#
# A 256-bit AVX path is selected at run time (inline cpuid + xgetbv test,
# so no helper function is ever called); if AVX is not available the
# routine falls back to plain SSE2, which is part of the x86-64 baseline.
# No AVX-512 instructions are used.  x and y are treated as unaligned,
# and rbx (callee-saved) is preserved around cpuid.
# ============================================================================

        .text
        .p2align 4
        .globl  axpy
        .type   axpy, @function
axpy:
        mov     %rdx, %r8               # keep y aside: cpuid zeroes edx/rdx

        test    %rdi, %rdi              # defensive (spec says n >= 1):
        jle     .Lquit                  # n <= 0 -> nothing to do

# ------------------------------------------------------------- feature test
        push    %rbx                    # rbx is callee-saved, cpuid destroys it
        mov     $1, %eax                # cpuid leaf 1
        cpuid
        and     $0x18000000, %ecx       # OSXSAVE (bit 27) | AVX (bit 28)
        cmp     $0x18000000, %ecx
        jne     .Luse_sse2
        xor     %ecx, %ecx              # XCR0 index 0
        .byte   0x0f, 0x01, 0xd0        # xgetbv: %edx:%eax = XCR0
        and     $0x6, %eax              # XMM (bit 1) and YMM (bit 2) enabled?
        cmp     $0x6, %eax
        jne     .Luse_sse2
        pop     %rbx
        jmp     .Lavx

.Luse_sse2:
        pop     %rbx

# ----------------------------------------------------- SSE2 path (2 lanes)
        unpcklpd %xmm0, %xmm0           # %xmm0 = { a, a }
        mov     %rdi, %rax              # %rax = elements still to process

.Lsse_blk8:                             # 8 doubles per iteration
        cmp     $8, %rax
        jb      .Lsse_blk2
        movupd    (%rsi), %xmm1
        movupd  16(%rsi), %xmm2
        movupd  32(%rsi), %xmm3
        movupd  48(%rsi), %xmm4
        movupd    (%r8),  %xmm5
        movupd  16(%r8),  %xmm6
        movupd  32(%r8),  %xmm7
        movupd  48(%r8),  %xmm8
        mulpd   %xmm0, %xmm1
        mulpd   %xmm0, %xmm2
        mulpd   %xmm0, %xmm3
        mulpd   %xmm0, %xmm4
        addpd   %xmm5, %xmm1
        addpd   %xmm6, %xmm2
        addpd   %xmm7, %xmm3
        addpd   %xmm8, %xmm4
        movupd  %xmm1,    (%r8)
        movupd  %xmm2,  16(%r8)
        movupd  %xmm3,  32(%r8)
        movupd  %xmm4,  48(%r8)
        sub     $8, %rax
        add     $64, %rsi
        add     $64, %r8
        jmp     .Lsse_blk8

.Lsse_blk2:                             # remaining pairs of doubles
        cmp     $2, %rax
        jb      .Lsse_last
        movupd  (%rsi), %xmm1
        movupd  (%r8),  %xmm5
        mulpd   %xmm0, %xmm1
        addpd   %xmm5, %xmm1
        movupd  %xmm1,  (%r8)
        sub     $2, %rax
        add     $16, %rsi
        add     $16, %r8
        jmp     .Lsse_blk2

.Lsse_last:                             # the final odd element, if any
        test    %rax, %rax
        jz      .Lsse_done
        movsd   (%rsi), %xmm1
        movsd   (%r8),  %xmm5
        mulsd   %xmm0, %xmm1
        addsd   %xmm5, %xmm1
        movsd   %xmm1,  (%r8)
.Lsse_done:
        ret

# -------------------------------------------------------- AVX path (4 lanes)
.Lavx:
        vbroadcastsd %xmm0, %ymm0       # %ymm0 = { a, a, a, a }
        mov     %rdi, %rax              # %rax = elements still to process

.Lavx_blk32:                            # 32 doubles per iteration
        cmp     $32, %rax
        jb      .Lavx_blk8
        vmovupd    (%rsi), %ymm1
        vmovupd  32(%rsi), %ymm2
        vmovupd  64(%rsi), %ymm3
        vmovupd  96(%rsi), %ymm4
        vmulpd   %ymm0, %ymm1, %ymm1
        vmulpd   %ymm0, %ymm2, %ymm2
        vmulpd   %ymm0, %ymm3, %ymm3
        vmulpd   %ymm0, %ymm4, %ymm4
        vaddpd    (%r8),  %ymm1, %ymm1
        vaddpd  32(%r8),  %ymm2, %ymm2
        vaddpd  64(%r8),  %ymm3, %ymm3
        vaddpd  96(%r8),  %ymm4, %ymm4
        vmovupd  %ymm1,    (%r8)
        vmovupd  %ymm2,  32(%r8)
        vmovupd  %ymm3,  64(%r8)
        vmovupd  %ymm4,  96(%r8)
        sub     $32, %rax
        add     $256, %rsi
        add     $256, %r8
        jmp     .Lavx_blk32

.Lavx_blk8:                             # 8 doubles per iteration
        cmp     $8, %rax
        jb      .Lavx_blk2
        vmovupd (%rsi), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  (%r8),  %ymm1, %ymm1
        vmovupd %ymm1,  (%r8)
        sub     $8, %rax
        add     $64, %rsi
        add     $64, %r8
        jmp     .Lavx_blk8

.Lavx_blk2:                             # remaining pairs (VEX-128: YMM state stays clean)
        cmp     $2, %rax
        jb      .Lavx_last
        vmovupd (%rsi), %xmm1
        vmulpd  %xmm0, %xmm1, %xmm1     # low half of %ymm0 is { a, a }
        vaddpd  (%r8),  %xmm1, %xmm1
        vmovupd %xmm1,  (%r8)
        sub     $2, %rax
        add     $16, %rsi
        add     $16, %r8
        jmp     .Lavx_blk2

.Lavx_last:                             # the final odd element, if any
        test    %rax, %rax
        jz      .Lavx_done
        vmovsd  (%rsi), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%r8),  %xmm1, %xmm1
        vmovsd  %xmm1,  (%r8)
.Lavx_done:
        vzeroupper
        ret

.Lquit:
        ret

        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
