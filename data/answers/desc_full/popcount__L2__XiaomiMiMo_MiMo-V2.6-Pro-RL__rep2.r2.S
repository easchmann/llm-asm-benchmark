# ----------------------------------------------------------------------
# void popcount(long n, const unsigned long *a, long *counts);
#
# System V AMD64:    rdi = n,  rsi = a,  rdx = counts
#
#     counts[i] = popcount64(a[i])   for 0 <= i < n
#
# SWAR algorithm on 64-bit lanes:
#     x = x - ((x >> 1) & 0x5555555555555555)
#     x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
#     x = (x + (x >> 4)) & 0x0f0f0f0f0f0f0f0f
#     popcount = sum of the 8 bytes of x
#
# VPSRLQ / PSRLQ shift inside 64-bit lanes, which is exactly what this
# sequence needs (the masks absorb the bits that shift in from the
# neighbouring byte).  VPSADBW / PSADBW does the final per-qword byte sum,
# so each 64-bit lane of the result already holds the value required by
# counts.
#
# AVX2 path: 4 qwords per iteration, SSE2 path: 2 qwords per iteration,
# scalar tail: 1 qword per iteration using the same SWAR sequence on a GPR.
#
# No calls.  No AVX-512.  GNU assembler, AT&T syntax.
# ----------------------------------------------------------------------

        .text
        .p2align 4
        .globl  popcount
        .type   popcount, @function
popcount:
        testq   %rdi, %rdi              # contract says n >= 1; be safe
        jle     .Lret

        pushq   %rbx                    # CPUID clobbers RBX (callee-saved)
        movq    %rdx, %r8               # counts must survive CPUID/XGETBV

        # ---- feature test: AVX + OSXSAVE + YMM OS state + AVX2 ----
        movl    $1, %eax
        xorl    %ecx, %ecx
        cpuid
        andl    $0x18000000, %ecx       # ECX[27] OSXSAVE, ECX[28] AVX
        cmpl    $0x18000000, %ecx
        jne     .Lsse2

        xorl    %ecx, %ecx
        xgetbv                          # XCR0 -> EDX:EAX
        andl    $6, %eax                # XMM (bit 1) and YMM (bit 2)
        cmpl    $6, %eax
        jne     .Lsse2

        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid
        testl   $0x20, %ebx             # EBX[5] = AVX2
        jz      .Lsse2

        # =================== AVX2 fast path ===================
        popq    %rbx
        movq    %r8, %rdx

        cmpq    $4, %rdi
        jb      .Ltail3                 # 1..3 words: scalar loop

        vmovdqu .Lm55(%rip), %ymm7
        vmovdqu .Lm33(%rip), %ymm8
        vmovdqu .Lm0f(%rip), %ymm9
        vpxor   %ymm6, %ymm6, %ymm6     # zero for VPSADBW

        movq    %rdi, %rcx
        shrq    $2, %rcx                # rcx = n / 4  ( >= 1 )

        .p2align 4
.Lvec4:
        vmovdqu (%rsi), %ymm0           # 4 unsigned longs

        vpsrlq  $1, %ymm0, %ymm1
        vpand   %ymm7, %ymm1, %ymm1
        vpsubb  %ymm1, %ymm0, %ymm0     # x = x - ((x >> 1) & 0x55..)

        vpsrlq  $2, %ymm0, %ymm1
        vpand   %ymm8, %ymm1, %ymm1
        vpand   %ymm8, %ymm0, %ymm2
        vpaddb  %ymm1, %ymm2, %ymm0     # x = (x & 33..) + ((x >> 2) & 33..)

        vpsrlq  $4, %ymm0, %ymm1
        vpaddb  %ymm1, %ymm0, %ymm0     # x = x + (x >> 4)
        vpand   %ymm9, %ymm0, %ymm0     # x = x & 0x0f..0f  -> byte counts

        vpsadbw %ymm6, %ymm0, %ymm0     # sum of 8 bytes per 64-bit lane
        vmovdqu %ymm0, (%rdx)           # counts[i] = 0..64, zero-extended

        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rcx
        jnz     .Lvec4

        vzeroupper

.Ltail3:
        movq    %rdi, %rcx
        andq    $3, %rcx                # 0..3 words left
        jz      .Lret
        jmp     .Lscalar

        # =================== SSE2 fallback path ===================
.Lsse2:
        popq    %rbx
        movq    %r8, %rdx

        cmpq    $2, %rdi
        jb      .Ltail1                 # 1 word: scalar loop

        movdqu  .Lm55(%rip), %xmm7
        movdqu  .Lm33(%rip), %xmm8
        movdqu  .Lm0f(%rip), %xmm9
        pxor    %xmm5, %xmm5            # zero for PSADBW

        movq    %rdi, %rcx
        shrq    $1, %rcx                # rcx = n / 2  ( >= 1 )

        .p2align 4
.Lvec2:
        movdqu  (%rsi), %xmm0           # 2 unsigned longs

        movdqa  %xmm0, %xmm1
        psrlq   $1, %xmm1
        pand    %xmm7, %xmm1
        psubb   %xmm1, %xmm0            # x = x - ((x >> 1) & 0x55..)

        movdqa  %xmm0, %xmm1
        psrlq   $2, %xmm1
        pand    %xmm8, %xmm1
        pand    %xmm8, %xmm0
        paddb   %xmm1, %xmm0            # x = (x & 33..) + ((x >> 2) & 33..)

        movdqa  %xmm0, %xmm1
        psrlq   $4, %xmm1
        paddb   %xmm1, %xmm0            # x = x + (x >> 4)
        pand    %xmm9, %xmm0            # x = x & 0x0f..0f  -> byte counts

        psadbw  %xmm5, %xmm0            # sum of 8 bytes per 64-bit lane
        movdqu  %xmm0, (%rdx)           # counts[i] = 0..64, zero-extended

        addq    $16, %rsi
        addq    $16, %rdx
        decq    %rcx
        jnz     .Lvec2

.Ltail1:
        movq    %rdi, %rcx
        andq    $1, %rcx                # 0..1 word left
        jz      .Lret

        # =================== scalar tail / fallback ===================
        .p2align 4
.Lscalar:
        movq    (%rsi), %rax

        movq    %rax, %r9
        shrq    $1, %r9
        movabsq $0x5555555555555555, %r10
        andq    %r10, %r9
        subq    %r9, %rax               # x = x - ((x >> 1) & 0x55..)

        movabsq $0x3333333333333333, %r10
        movq    %rax, %r9
        shrq    $2, %r9
        andq    %r10, %r9
        andq    %r10, %rax
        addq    %r9, %rax               # x = (x & 33..) + ((x >> 2) & 33..)

        movq    %rax, %r9
        shrq    $4, %r9
        addq    %r9, %rax               # x = x + (x >> 4)
        movabsq $0x0f0f0f0f0f0f0f0f, %r10
        andq    %r10, %rax              # x = x & 0x0f..0f  -> byte counts

        movabsq $0x0101010101010101, %r10
        imulq   %r10, %rax
        shrq    $56, %rax               # sum of the 8 bytes, 0..64

        movq    %rax, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jnz     .Lscalar

.Lret:
        ret

        .size   popcount, .-popcount

        .section .rodata
        .p2align 5
.Lm55:
        .rep 4
        .quad 0x5555555555555555
        .endr
.Lm33:
        .rep 4
        .quad 0x3333333333333333
        .endr
.Lm0f:
        .rep 4
        .quad 0x0f0f0f0f0f0f0f0f
        .endr

        .section .note.GNU-stack,"",@progbits
