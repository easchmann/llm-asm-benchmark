/* popcount.S
 *
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * For every 64-bit element a[i], stores the number of set bits into the
 * corresponding element of counts[i], i = 0 .. n-1.
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
 * Entry: rdi = n, rsi = a, rdx = counts.
 *
 * Kernel: the classic SWAR popcount reduction, vectorized:
 *
 *      x -=  (x >> 1) & 0x5555...
 *      x  =  (x & 0x3333...) + ((x >> 2) & 0x3333...)
 *      x  =  (x + (x >> 4)) & 0x0f0f...      (per-byte bit counts)
 *      count = sum of the 8 bytes  (done with psadbw against zero)
 *
 * The SIMD shifts use psrlw (per 16-bit lane). All bit positions where a
 * 16-bit psrlw would differ from a true 64-bit shift fall exactly on
 * mask positions that are 0 (0x5555.. / 0x3333.. / 0x0f0f.. have no bits
 * at those positions), so the sequence is bit-for-bit equivalent to the
 * whole-word SWAR popcount. The POPCNT instruction itself is not used.
 *
 * Dispatch: cpuid/xgetbv at entry (no calls). A 256-bit AVX2 loop is
 * used when CPU and OS both support it, otherwise the SSE2 loop (SSE2
 * is baseline on x86-64). Remaining < 4 elements are handled by a small
 * scalar SWAR loop that is shared by both paths. No AVX-512 anywhere.
 */

    .section .rodata
    .balign 32
.Lconst55:
    .quad 0x5555555555555555, 0x5555555555555555
    .quad 0x5555555555555555, 0x5555555555555555
    .balign 32
.Lconst33:
    .quad 0x3333333333333333, 0x3333333333333333
    .quad 0x3333333333333333, 0x3333333333333333
    .balign 32
.Lconst0f:
    .quad 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f

    .text
    .p2align 4
    .globl popcount
    .type  popcount, @function

/* PCOUNT_X src, tmp : popcount of the two 64-bit lanes of an XMM reg.
 * Requires masks in xmm8 (0x55..), xmm9 (0x33..), xmm10 (0x0f..).
 * tmp must differ from src. */
.macro PCOUNT_X src, tmp
    movdqa  \src, \tmp
    psrlw   $1, \tmp
    pand    %xmm8, \tmp             /* tmp = (x >> 1) & 0x55... */
    psubq   \tmp, \src              /* x -= tmp (per 64-bit lane) */
    movdqa  \src, \tmp
    psrlw   $2, \tmp
    pand    %xmm9, \tmp
    pand    %xmm9, \src
    paddq   \tmp, \src              /* x = (x & 0x33) + ((x >> 2) & 0x33) */
    movdqa  \src, \tmp
    psrlw   $4, \tmp
    paddq   \tmp, \src              /* x += (x >> 4) */
    pand    %xmm10, \src            /* per-byte bit counts */
    pxor    \tmp, \tmp
    psadbw  \tmp, \src              /* per 64-bit lane: sum of bytes */
.endm

/* PCOUNT_Y tmp : popcount of the four 64-bit lanes of ymm0.
 * Requires masks in ymm8 (0x55..), ymm9 (0x33..), ymm10 (0x0f..). */
.macro PCOUNT_Y tmp
    vmovdqa %ymm0, \tmp
    vpsrlw  $1, \tmp, \tmp
    vpand   %ymm8, \tmp, \tmp
    vpsubq  \tmp, %ymm0, %ymm0
    vmovdqa %ymm0, \tmp
    vpsrlw  $2, \tmp, \tmp
    vpand   %ymm9, \tmp, \tmp
    vpand   %ymm9, %ymm0, %ymm0
    vpaddq  \tmp, %ymm0, %ymm0
    vmovdqa %ymm0, \tmp
    vpsrlw  $4, \tmp, \tmp
    vpaddq  \tmp, %ymm0, %ymm0
    vpand   %ymm10, %ymm0, %ymm0
    vpxor   \tmp, \tmp, \tmp
    vpsadbw \tmp, %ymm0, %ymm0
.endm

popcount:
    /* rdi = n, rsi = a, rdx = counts */
    test    %rdi, %rdi
    jle     .Ldone                  /* n <= 0: nothing to do */

    push    %rbx                    /* cpuid clobbers rbx (callee-saved) */
    mov     %rdx, %r11              /* counts pointer (cpuid clobbers rdx) */

    /* ------------- CPU feature detection (cpuid / xgetbv) ------------- */
    xor     %eax, %eax
    cpuid                           /* eax = highest standard leaf */
    cmp     $7, %eax
    jb      .Lsse
    mov     $1, %eax
    cpuid
    test    $0x08000000, %ecx       /* OSXSAVE? (leaf 1, ECX bit 27) */
    jz      .Lsse
    mov     $7, %eax
    xor     %ecx, %ecx
    cpuid
    test    $0x20, %ebx             /* AVX2? (leaf 7, EBX bit 5) */
    jz      .Lsse
    xor     %ecx, %ecx
    xgetbv                          /* XCR0 -> edx:eax */
    and     $0x6, %eax              /* XMM (bit 1) and YMM (bit 2) state? */
    cmp     $0x6, %eax
    jne     .Lsse
    pop     %rbx
    jmp     .Lavx2

.Lsse:                              /* plain SSE2 (x86-64 baseline) */
    pop     %rbx
    movdqa  .Lconst55(%rip), %xmm8
    movdqa  .Lconst33(%rip), %xmm9
    movdqa  .Lconst0f(%rip), %xmm10

.Lsse_loop:                         /* 4 elements per iteration */
    cmp     $4, %rdi
    jb      .Ltail
    movdqu  (%rsi), %xmm0
    movdqu  16(%rsi), %xmm1
    PCOUNT_X %xmm0, %xmm2
    PCOUNT_X %xmm1, %xmm2
    movdqu  %xmm0, (%r11)
    movdqu  %xmm1, 16(%r11)
    add     $32, %rsi
    add     $32, %r11
    sub     $4, %rdi
    jnz     .Lsse_loop
    jmp     .Ldone

.Lavx2:                             /* AVX2 fast path */
    vmovdqu .Lconst55(%rip), %ymm8
    vmovdqu .Lconst33(%rip), %ymm9
    vmovdqu .Lconst0f(%rip), %ymm10

.Lavx2_loop:                        /* 4 elements per iteration */
    cmp     $4, %rdi
    jb      .Lavx2_tail
    vmovdqu (%rsi), %ymm0
    PCOUNT_Y %ymm2
    vmovdqu %ymm0, (%r11)
    add     $32, %rsi
    add     $32, %r11
    sub     $4, %rdi
    jnz     .Lavx2_loop
    vzeroupper
    jmp     .Ldone
.Lavx2_tail:
    vzeroupper
    jmp     .Ltail

.Ltail:                             /* remaining 1..3 elements: scalar SWAR */
    movabs $0x5555555555555555, %r8
    movabs $0x3333333333333333, %r9
    movabs $0x0f0f0f0f0f0f0f0f, %r10
.Ltail_loop:
    mov     (%rsi), %rax            /* x */
    mov     %rax, %rcx
    shr     $1, %rcx
    and     %r8, %rcx
    sub     %rcx, %rax              /* x -= (x >> 1) & 0x55... */
    mov     %rax, %rcx
    shr     $2, %rcx
    and     %r9, %rcx
    and     %r9, %rax
    add     %rcx, %rax              /* x = (x & 0x33) + ((x >> 2) & 0x33) */
    mov     %rax, %rcx
    shr     $4, %rcx
    add     %rcx, %rax              /* x += x >> 4 */
    and     %r10, %rax              /* per-byte bit counts */
    movabs $0x0101010101010101, %rcx
    imul    %rcx, %rax              /* sum the 8 bytes (no cross-byte carry) */
    shr     $56, %rax
    mov     %rax, (%r11)
    add     $8, %rsi
    add     $8, %r11
    dec     %rdi
    jnz     .Ltail_loop

.Ldone:
    ret
    .size popcount, .-popcount

    .section .note.GNU-stack, "", @progbits
