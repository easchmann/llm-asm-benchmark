# ============================================================================
#  void axpy(long n, double a, const double *x, double *y)
#
#      y[i] = a * x[i] + y[i]        for i = 0 .. n-1
#
#  GNU assembler, AT&T syntax, x86-64 Linux, System V AMD64 ABI.
#
#    Incoming:   %rdi = n   %xmm0 = a   %rsi = x   %rdx = y
#
#  A 256-bit AVX path is selected at run time (inline cpuid + xgetbv test,
#  no helper functions); otherwise the plain SSE2 x86-64 baseline path is
#  used.  No AVX-512.
#
#  Note on element accounting (this was the bug in the previous version):
#  a YMM register holds 32 bytes = 4 doubles, an XMM register 16 bytes = 2
#  doubles.  Every loop below consumes EXACTLY as many elements from the
#  counter (%rax) and from the pointers (%rsi/%r8) as it actually touches,
#  so no element is ever skipped and no element is processed twice.
#  The scalar broadcast is done through memory (AVX1 form of vbroadcastsd),
#  so the AVX path needs only AVX1, not AVX2.
# ============================================================================

        .text
        .p2align 4
        .globl  axpy
        .type   axpy, @function
axpy:
        mov     %rdx, %r8               # %r8 = y  (cpuid/xgetbv destroy %rdx)

        test    %rdi, %rdi              # defensive (spec says n >= 1):
        jle     .Lquit                  # n <= 0 -> nothing to do

        push    %rbx                    # rbx is callee-saved; cpuid kills it
        sub     $24, %rsp               # scratch slot for the scalar broadcast

# ------------------------------------------------------------- feature test
        mov     $1, %eax                # cpuid leaf 1
        cpuid
        and     $0x18000000, %ecx       # OSXSAVE (bit 27) | AVX (bit 28)
        cmp     $0x18000000, %ecx
        jne     .Luse_sse2
        xor     %ecx, %ecx              # XCR0 index 0
        .byte   0x0f, 0x01, 0xd0        # xgetbv: %edx:%eax = XCR0
        and     $0x6, %eax              # XMM (bit1) + YMM (bit2) enabled?
        cmp     $0x6, %eax
        jne     .Luse_sse2
        vmovsd  %xmm0, (%rsp)           # spill scalar a        (AVX1)
        vbroadcastsd (%rsp), %ymm0      # %ymm0 = { a,a,a,a }   (AVX1, mem form)
        add     $24, %rsp
        pop     %rbx
        jmp     .Lavx

.Luse_sse2:
        add     $24, %rsp
        pop     %rbx

# ============================================================ SSE2 fallback
        unpcklpd %xmm0, %xmm0           # %xmm0 = { a, a }
        mov     %rdi, %rax              # %rax = elements left

.Lsse_blk8:                             # ---- 8 doubles per iteration (4 x xmm)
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
        sub     $8, %rax                # 4 xmm * 2 doubles  = 8  consumed
        add     $64, %rsi               # 64 bytes           = 8  doubles
        add     $64, %r8
        jmp     .Lsse_blk8

.Lsse_blk2:                             # ---- 2 doubles (1 x xmm)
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

.Lsse_last:                             # ---- final odd double, if any
        test    %rax, %rax
        jz      .Lsse_done
        movsd   (%rsi), %xmm1
        movsd   (%r8),  %xmm5
        mulsd   %xmm0, %xmm1
        addsd   %xmm5, %xmm1
        movsd   %xmm1,  (%r8)
.Lsse_done:
        ret

# ================================================================ AVX path
.Lavx:
        mov     %rdi, %rax              # %rax = elements left

.Lavx_blk16:                            # ---- 16 doubles per iteration (4 x ymm)
        cmp     $16, %rax
        jb      .Lavx_blk4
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
        sub     $16, %rax               # 4 ymm * 4 doubles = 16  consumed
        add     $128, %rsi              # 128 bytes         = 16  doubles
        add     $128, %r8
        jmp     .Lavx_blk16

.Lavx_blk4:                             # ---- 4 doubles (1 x ymm)
        cmp     $4, %rax
        jb      .Lavx_blk2
        vmovupd (%rsi), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  (%r8),  %ymm1, %ymm1
        vmovupd %ymm1,  (%r8)
        sub     $4, %rax
        add     $32, %rsi               # 32 bytes = 4 doubles
        add     $32, %r8
        jmp     .Lavx_blk4

.Lavx_blk2:                             # ---- 2 doubles (1 x xmm, %xmm0 = {a,a})
        cmp     $2, %rax
        jb      .Lavx_last
        vmovupd (%rsi), %xmm1
        vmulpd  %xmm0, %xmm1, %xmm1
        vaddpd  (%r8),  %xmm1, %xmm1
        vmovupd %xmm1,  (%r8)
        sub     $2, %rax
        add     $16, %rsi
        add     $16, %r8
        jmp     .Lavx_blk2

.Lavx_last:                             # ---- final odd double, if any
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
