# ---------------------------------------------------------------------------
#   void popcount(long n, const unsigned long *a, long *counts);
#
#   Computes, for each i in [0, n):
#       counts[i] = number of 1-bits in a[i]
#   (the Kernighan loop is exactly the population count of the 64-bit value)
#
# System V AMD64:  rdi = n,  rsi = a,  rdx = counts
#
# The arguments are moved into callee-saved registers right away, because the
# CPUID / XGETBV register dump used for the AVX2 capability check destroys
# eax, ebx, ecx and edx.
#
# Kernels:
#   scalar : SWAR popcount (shift / mask / multiply) - always available
#   AVX2   : nibble split -> vpshufb table lookup -> vpaddb -> vpsadbw
#            vpsadbw sums the 8 byte popcounts of each quadword into the low
#            16 bits of the corresponding 64-bit lane, i.e. exactly one
#            "long" popcount per lane (0..64, no upper bits set).
#
# All comments are '#' line comments: no C block comments are used anywhere.
# ---------------------------------------------------------------------------


# ---------------------------------------------------------------------------
# swar_count:  popcount of the quadword at mem -> dst
#              scratch registers: tmp, k
# ---------------------------------------------------------------------------
        .macro  swar_count mem, dst, tmp, k
        movq    \mem, \dst
        movq    \dst, \tmp
        shrq    $1, \tmp
        movabsq $0x5555555555555555, \k
        andq    \k, \tmp
        subq    \tmp, \dst              # 2-bit group sums (0..2)
        movq    \dst, \tmp
        shrq    $2, \tmp
        movabsq $0x3333333333333333, \k
        andq    \k, \tmp
        andq    \k, \dst
        addq    \tmp, \dst              # 4-bit group sums (0..4)
        movq    \dst, \tmp
        shrq    $4, \tmp
        addq    \tmp, \dst              # 8-bit sums (0..8)
        movabsq $0x0f0f0f0f0f0f0f0f, \k
        andq    \k, \dst
        movabsq $0x0101010101010101, \k
        imulq   \k, \dst                # horizontal add of the 8 bytes
        shrq    $56, \dst
        .endm

        .text
        .globl  popcount
        .type   popcount, @function
        .p2align 4

popcount:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        # save the arguments away from registers CPUID destroys
        movq    %rdi, %r12              # n
        movq    %rsi, %r13              # a
        movq    %rdx, %r14              # counts

        # ------------------- AVX2 availability test -------------------
        xorl    %eax, %eax
        cpuid                           # eax = max basic leaf
        cmpl    $7, %eax
        jb      .Lnoavx2

        movl    $1, %eax
        cpuid                           # ecx:edx feature flags
        movl    %ecx, %eax
        andl    $0x18000000, %eax       # OSXSAVE(27) | AVX(28)
        cmpl    $0x18000000, %eax
        jne     .Lnoavx2

        xorl    %ecx, %ecx
        xgetbv
        andl    $6, %eax                # XCR0: bit0 SSE, bit1 YMM state
        cmpl    $6, %eax
        jne     .Lnoavx2

        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid
        testl   $0x20, %ebx             # EBX bit 5 = AVX2
        jz      .Lnoavx2

        jmp     .Lavx2

# ============================= scalar kernel ==============================
        .p2align 4
.Lnoavx2:
        movq    %r12, %rcx
        testq   %rcx, %rcx
        jz      .Ldone
        .p2align 4
.Lscalar_loop:
        swar_count 0(%r13), %r8, %r9, %r10
        movq    %r8, 0(%r14)
        addq    $8, %r13
        addq    $8, %r14
        decq    %rcx
        jnz     .Lscalar_loop

.Ldone:
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

# =============================== AVX2 kernel =============================
        .p2align 4
.Lavx2:
        movq    %r12, %rcx
        andq    $7, %rcx                # scalar head = n mod 8
        movq    %r12, %rdi
        subq    %rcx, %rdi              # remainder is a multiple of 8

        testq   %rcx, %rcx
        jz      .Lvec_body
        .p2align 4
.Lavx2_head:
        swar_count 0(%r13), %r8, %r9, %r10
        movq    %r8, 0(%r14)
        addq    $8, %r13
        addq    $8, %r14
        decq    %rcx
        jnz     .Lavx2_head

        .p2align 4
.Lvec_body:
        vmovdqu .Ltable(%rip), %ymm8    # nibble popcount table (2 lanes)
        vmovdqu .Lmask(%rip),  %ymm12   # 0x0f in every byte
        vpxor   %ymm9, %ymm9, %ymm9     # zero for vpsadbw

        testq   %rdi, %rdi
        jz      .Lavx2_done

        .p2align 4
.Lavx2_loop:
        vmovdqu   0(%r13), %ymm0
        vmovdqu  32(%r13), %ymm1
        addq     $64, %r13

        vpsrlw   $4, %ymm0, %ymm2       # high nibbles (word shift then mask)
        vpsrlw   $4, %ymm1, %ymm3
        vpand    %ymm12, %ymm2, %ymm2
        vpand    %ymm12, %ymm3, %ymm3
        vpand    %ymm12, %ymm0, %ymm0   # low nibbles
        vpand    %ymm12, %ymm1, %ymm1

        vpshufb  %ymm0, %ymm8, %ymm0    # popcount of the low nibbles
        vpshufb  %ymm2, %ymm8, %ymm2    # popcount of the high nibbles
        vpshufb  %ymm1, %ymm8, %ymm1
        vpshufb  %ymm3, %ymm8, %ymm3

        vpaddb   %ymm2, %ymm0, %ymm0    # popcount of every byte
        vpaddb   %ymm3, %ymm1, %ymm1

        vpsadbw  %ymm9, %ymm0, %ymm0    # per 64-bit lane -> one long
        vpsadbw  %ymm9, %ymm1, %ymm1

        vmovdqu  %ymm0,  0(%r14)        # 4 longs
        vmovdqu  %ymm1, 32(%r14)
        addq     $64, %r14

        subq     $8, %rdi
        jnz      .Lavx2_loop

.Lavx2_done:
        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   popcount, .-popcount

# ------------------------------- constants -------------------------------
        .section .rodata
        .p2align 5
.Ltable:
        # popcount(0..15), repeated for both 128-bit lanes of a ymm register
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lmask:
        .fill 32, 1, 0x0f

        .section .note.GNU-stack,"",@progbits
