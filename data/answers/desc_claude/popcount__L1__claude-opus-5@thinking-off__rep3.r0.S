/* call-id: 681488 */
/* void popcount(long n, const unsigned long *a, long *counts)
 *
 * counts[i] = popcount(a[i])  for i in [0, n)
 *
 * rdi = n, rsi = a, rdx = counts
 *
 * Strategy:
 *   - Detect POPCNT support via CPUID (leaf 1, ECX bit 23).
 *   - If present: scalar loop using popcnt (unrolled by 4).
 *   - Otherwise: AVX2 / SSE2 nibble lookup (pshufb) vectorized path,
 *     falling back to a scalar SWAR tail.
 *
 * Only SSE2/AVX/AVX2 are used; no AVX-512, no external calls.
 */

        .text
        .globl  popcount
        .type   popcount, @function

popcount:
        .cfi_startproc
        testq   %rdi, %rdi
        jle     .Lret_early

        pushq   %rbx
        .cfi_def_cfa_offset 16
        .cfi_offset %rbx, -16

        /* ---- feature detection -------------------------------------- */
        /* Save args: CPUID clobbers eax/ebx/ecx/edx. */
        movq    %rdi, %r8               /* n      */
        movq    %rsi, %r9               /* a      */
        movq    %rdx, %r10              /* counts */

        /* Check max CPUID leaf first. */
        xorl    %eax, %eax
        cpuid
        xorl    %r11d, %r11d            /* r11d = has_popcnt flag */
        testl   %eax, %eax
        je      .Lhave_flags            /* leaf 1 unavailable */

        movl    $1, %eax
        xorl    %ecx, %ecx
        cpuid
        btl     $23, %ecx               /* ECX bit 23 = POPCNT */
        jnc     .Lhave_flags
        movl    $1, %r11d

.Lhave_flags:
        /* Also probe AVX2 (leaf 7, EBX bit 5) for the fallback path.   */
        /* Requires OSXSAVE + AVX enabled in XCR0, else stick to SSE2.  */
        xorl    %ebx, %ebx              /* ebx = has_avx2 flag */
        xorl    %eax, %eax
        cpuid
        cmpl    $7, %eax
        jb      .Lflags_done

        movl    $1, %eax
        xorl    %ecx, %ecx
        cpuid
        btl     $27, %ecx               /* OSXSAVE */
        jnc     .Lflags_done
        btl     $28, %ecx               /* AVX */
        jnc     .Lflags_done

        xorl    %ecx, %ecx
        xgetbv                          /* -> edx:eax = XCR0 */
        andl    $0x6, %eax              /* XMM | YMM state saved? */
        cmpl    $0x6, %eax
        jne     .Lflags_done

        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid
        btl     $5, %ebx                /* AVX2 */
        jnc     .Lno_avx2
        movl    $1, %ebx
        jmp     .Lflags_done
.Lno_avx2:
        xorl    %ebx, %ebx

.Lflags_done:
        /* Restore args into their working registers. */
        movq    %r8,  %rdi              /* n      */
        movq    %r9,  %rsi              /* a      */
        movq    %r10, %rdx              /* counts */

        testl   %r11d, %r11d
        jne     .Lpopcnt_path
        testl   %ebx, %ebx
        jne     .Lavx2_path
        jmp     .Lswar_path

/* ================================================================== */
/*  Path 1: hardware POPCNT, scalar, unrolled by 4                    */
/* ================================================================== */
.Lpopcnt_path:
        movq    %rdi, %rcx
        andq    $-4, %rcx               /* rcx = n & ~3 */
        xorq    %rax, %rax              /* i = 0 */
        testq   %rcx, %rcx
        je      .Lpc_tail

        .p2align 4
.Lpc_loop4:
        popcntq (%rsi,%rax,8), %r8
        popcntq 8(%rsi,%rax,8), %r9
        popcntq 16(%rsi,%rax,8), %r10
        popcntq 24(%rsi,%rax,8), %r11
        movq    %r8,  (%rdx,%rax,8)
        movq    %r9,  8(%rdx,%rax,8)
        movq    %r10, 16(%rdx,%rax,8)
        movq    %r11, 24(%rdx,%rax,8)
        addq    $4, %rax
        cmpq    %rcx, %rax
        jb      .Lpc_loop4

.Lpc_tail:
        cmpq    %rdi, %rax
        jae     .Ldone
        .p2align 4
.Lpc_loop1:
        popcntq (%rsi,%rax,8), %r8
        movq    %r8, (%rdx,%rax,8)
        addq    $1, %rax
        cmpq    %rdi, %rax
        jb      .Lpc_loop1
        jmp     .Ldone

/* ================================================================== */
/*  Path 2: AVX2 nibble lookup (pshufb), 4 qwords per iteration       */
/* ================================================================== */
.Lavx2_path:
        vmovdqa .Lnib_lut(%rip), %ymm6  /* nibble popcount table x2 */
        vmovdqa .Lmask_0f(%rip), %ymm7  /* 0x0f broadcast           */
        vpxor   %xmm8, %xmm8, %xmm8     /* zero (for sad)           */

        movq    %rdi, %rcx
        andq    $-4, %rcx               /* multiples of 4 qwords */
        xorq    %rax, %rax
        testq   %rcx, %rcx
        je      .Lavx_tail

        .p2align 4
.Lavx_loop:
        vmovdqu (%rsi,%rax,8), %ymm0    /* 4 x u64 */

        vpsrlw  $4, %ymm0, %ymm1
        vpand   %ymm7, %ymm0, %ymm0     /* low nibbles  */
        vpand   %ymm7, %ymm1, %ymm1     /* high nibbles */
        vpshufb %ymm0, %ymm6, %ymm0
        vpshufb %ymm1, %ymm6, %ymm1
        vpaddb  %ymm1, %ymm0, %ymm0     /* per-byte popcounts, max 8 */

        /* Horizontal sum of each 8-byte group -> qword counts. */
        vpsadbw %ymm8, %ymm0, %ymm0

        vmovdqu %ymm0, (%rdx,%rax,8)
        addq    $4, %rax
        cmpq    %rcx, %rax
        jb      .Lavx_loop

.Lavx_tail:
        vzeroupper
        cmpq    %rdi, %rax
        jae     .Ldone
        jmp     .Lswar_from_rax

/* ================================================================== */
/*  Path 3: scalar SWAR popcount (no POPCNT, no AVX2)                 */
/* ================================================================== */
.Lswar_path:
        xorq    %rax, %rax
.Lswar_from_rax:
        movq    $0x5555555555555555, %r10
        movq    $0x3333333333333333, %r11
        movq    $0x0f0f0f0f0f0f0f0f, %rbx
        movq    $0x0101010101010101, %rcx

        .p2align 4
.Lswar_loop:
        movq    (%rsi,%rax,8), %r8

        movq    %r8, %r9
        shrq    $1, %r9
        andq    %r10, %r9
        subq    %r9, %r8                /* pairs */

        movq    %r8, %r9
        shrq    $2, %r9
        andq    %r11, %r8
        andq    %r11, %r9
        addq    %r9, %r8                /* nibbles */

        movq    %r8, %r9
        shrq    $4, %r9
        addq    %r9, %r8
        andq    %rbx, %r8               /* bytes */

        imulq   %rcx, %r8               /* sum bytes into top byte */
        shrq    $56, %r8

        movq    %r8, (%rdx,%rax,8)
        addq    $1, %rax
        cmpq    %rdi, %rax
        jb      .Lswar_loop

.Ldone:
        popq    %rbx
        .cfi_def_cfa_offset 8
        ret

.Lret_early:
        ret
        .cfi_endproc
        .size   popcount, .-popcount

/* ------------------------------------------------------------------ */
        .section .rodata
        .p2align 5
.Lnib_lut:
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .p2align 5
.Lmask_0f:
        .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
        .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
        .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
        .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f

        .section .note.GNU-stack,"",@progbits
