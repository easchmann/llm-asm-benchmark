/* popcount(long n, const unsigned long *a, long *counts)
 *
 * System V AMD64 ABI:   %rdi = n,  %rsi = a,  %rdx = counts
 *
 * For every i in [0, n) write counts[i] = popcount(a[i])  (value 0..64).
 *
 * Algorithm: SWAR bit counting per 64-bit lane of a vector
 *     v1 = v - ((v >> 1) & 0x5555...)
 *     v2 = (v1 & 0x3333...) + ((v1 >> 2) & 0x3333...)
 *     v3 = (v2 + (v2 >> 4)) & 0x0F0F...      /* count per input byte, 0..8 */
 *     r  = psadbw(v3, zero)                  /* sum per 64-bit lane, 0..64 */
 * All shifts are 64-bit-lane shifts (psrlq), so nothing crosses element
 * boundaries; result lanes are stored directly as 8-byte longs.
 *
 * Widths: AVX2 (4 elements / 32 bytes) -> SSE2 (2 elements / 16 bytes)
 *         -> scalar tail (1 element).  Vector accesses never go past the
 *         end of either array.  A CPU/OS check gates the AVX2 path, so the
 *         code also runs on plain SSE2 machines (no VEX insn is executed
 *         there, in particular no vzeroupper).
 */

        .text
        .globl  popcount
        .type   popcount, @function
popcount:
        pushq   %rbx                    /* cpuid destroys %ebx */

        /* counts pointer; cpuid / xgetbv clobber %edx */
        movq    %rdx, %r10

        /* ---- SWAR masks (SSE2, always available) ---- */
        movabs  $0x5555555555555555, %rax
        movq    %rax, %xmm5
        punpcklqdq %xmm5, %xmm5
        movabs  $0x3333333333333333, %rax
        movq    %rax, %xmm6
        punpcklqdq %xmm6, %xmm6
        movabs  $0x0F0F0F0F0F0F0F0F, %rax
        movq    %rax, %xmm7
        punpcklqdq %xmm7, %xmm7
        pxor    %xmm4, %xmm4            /* zero, for psadbw */

        /* ---- capability test: AVX2 + OS support for YMM state ---- */
        xorl    %eax, %eax
        xorl    %ecx, %ecx
        cpuid                           /* EAX = max basic leaf */
        cmpl    $7, %eax
        jb      .Lsse2
        movl    $1, %eax
        xorl    %ecx, %ecx
        cpuid                           /* ECX = feature flags */
        andl    $0x18000000, %ecx       /* OSXSAVE (bit 27) | AVX (bit 28) */
        cmpl    $0x18000000, %ecx
        jne     .Lsse2
        xorl    %ecx, %ecx
        xgetbv                          /* EDX:EAX = XCR0 */
        andl    $6, %eax                /* XMM (bit 0) and YMM (bit 1) */
        cmpl    $6, %eax
        jne     .Lsse2
        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid                           /* EBX = extended feature flags */
        testl   $0x20, %ebx             /* AVX2 = bit 5 */
        jz      .Lsse2

        /* ---- Stage A: AVX2, 4 elements per iteration ---- */
        vpbroadcastq %xmm5, %ymm5
        vpbroadcastq %xmm6, %ymm6
        vpbroadcastq %xmm7, %ymm7
        vpxor   %ymm4, %ymm4, %ymm4

.Lavx4:
        cmpq    $4, %rdi
        jb      .Lavx4_done

        vmovdqu (%rsi), %ymm0           /* 4 elements of a */

        vpsrlq  $1, %ymm0, %ymm1        /* count in 2-bit groups */
        vpand   %ymm5, %ymm1, %ymm1
        vpsubb  %ymm1, %ymm0, %ymm0     /* v1 = v - ((v >> 1) & 0x55...) */

        vpsrlq  $2, %ymm0, %ymm1        /* count in 4-bit groups */
        vpand   %ymm6, %ymm1, %ymm1
        vpand   %ymm6, %ymm0, %ymm2
        vpaddb  %ymm1, %ymm2, %ymm0     /* v2 = (v1 & 0x33...) + ((v1 >> 2) & 0x33...) */

        vpsrlq  $4, %ymm0, %ymm1        /* count per byte */
        vpaddb  %ymm1, %ymm0, %ymm0
        vpand   %ymm7, %ymm0, %ymm0     /* v3 = (v2 + (v2 >> 4)) & 0x0F... */

        vpsadbw %ymm4, %ymm0, %ymm0     /* sum of the 8 bytes of each lane */

        vmovdqu %ymm0, (%r10)           /* counts[i..i+3] */
        addq    $32, %rsi
        addq    $32, %r10
        subq    $4, %rdi
        jmp     .Lavx4

.Lavx4_done:
        vzeroupper

        /* ---- Stage B: SSE2, 2 elements per iteration ---- */
.Lsse2:
        cmpq    $2, %rdi
        jb      .Ltail

        movdqu  (%rsi), %xmm0

        movdqa  %xmm0, %xmm1
        psrlq   $1, %xmm1
        pand    %xmm5, %xmm1
        psubb   %xmm1, %xmm0             /* v1 */

        movdqa  %xmm0, %xmm1
        psrlq   $2, %xmm1
        pand    %xmm6, %xmm1
        movdqa  %xmm0, %xmm2
        pand    %xmm6, %xmm2
        paddb   %xmm1, %xmm2             /* v2 */

        movdqa  %xmm2, %xmm1
        psrlq   $4, %xmm1
        paddb   %xmm1, %xmm2
        pand    %xmm7, %xmm2             /* v3 */

        psadbw  %xmm4, %xmm2             /* sum per 64-bit lane */

        movdqu  %xmm2, (%r10)            /* counts[i..i+1] */
        addq    $16, %rsi
        addq    $16, %r10
        subq    $2, %rdi
        jmp     .Lsse2

        /* ---- Stage C: scalar tail, at most one element ---- */
.Ltail:
        testq   %rdi, %rdi
        jz      .Ldone

        movq    (%rsi), %rax            /* x = a[i] */
        movq    %rax, %rcx
        shrq    $1, %rcx
        movabs  $0x5555555555555555, %r8
        andq    %r8, %rcx
        subq    %rcx, %rax              /* counts in 2-bit groups */

        movq    %rax, %rcx
        shrq    $2, %rcx
        movabs  $0x3333333333333333, %r8
        andq    %r8, %rcx
        andq    %r8, %rax
        addq    %rcx, %rax              /* counts in 4-bit groups */

        movq    %rax, %rcx
        shrq    $4, %rcx
        addq    %rcx, %rax
        movabs  $0x0F0F0F0F0F0F0F0F, %r8
        andq    %r8, %rax              /* counts per byte, 0..8 */

        movabs  $0x0101010101010101, %r8
        imulq   %r8, %rax
        shrq    $56, %rax              /* total count, 0..64 */

        movq    %rax, (%r10)            /* counts[i] */

.Ldone:
        popq    %rbx
        ret
        .size   popcount, .-popcount

        .section .note.GNU-stack,"",@progbits
