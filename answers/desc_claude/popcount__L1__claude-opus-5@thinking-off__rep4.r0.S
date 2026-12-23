/* call-id: 000075 */
/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *   counts[i] = popcount(a[i])
 *
 * rdi = n, rsi = a, rdx = counts
 *
 * Strategy: SWAR population count, no POPCNT instruction needed.
 *   x -= (x >> 1) & 0x5555555555555555
 *   x  = (x & 0x3333...) + ((x >> 2) & 0x3333...)
 *   x  = (x + (x >> 4)) & 0x0f0f0f0f0f0f0f0f
 *   x  = (x * 0x0101010101010101) >> 56
 *
 * The main loop processes 4 elements at a time with AVX2 (using
 * vpmuludq-free byte summation via vpsadbw against zero, which gives
 * the sum of the 8 bytes of each qword -- exactly the popcount).
 * The tail is handled scalar.
 */

    .text
    .globl  popcount
    .type   popcount, @function
    .p2align 4
popcount:
    testq   %rdi, %rdi
    jle     .Ldone

    /* Decide whether to use the AVX2 path. */
    cmpq    $4, %rdi
    jl      .Lscalar_prologue

    /* ---- Check for AVX2 support (CPUID leaf 7, EBX bit 5) ---- */
    /* Save callee-clobbered-by-cpuid regs we care about. */
    pushq   %rbx
    pushq   %rbp
    movq    %rdi, %rbp              /* keep n */

    /* Need OSXSAVE + AVX (leaf 1 ECX bits 27, 28) before XGETBV. */
    movl    $0, %eax
    cpuid
    cmpl    $7, %eax
    jb      .Lno_avx2

    movl    $1, %eax
    xorl    %ecx, %ecx
    cpuid
    movl    %ecx, %r8d
    andl    $0x18000000, %r8d       /* bit27 OSXSAVE | bit28 AVX */
    cmpl    $0x18000000, %r8d
    jne     .Lno_avx2

    xorl    %ecx, %ecx
    xgetbv                          /* -> edx:eax */
    andl    $0x6, %eax              /* XMM state | YMM state */
    cmpl    $0x6, %eax
    jne     .Lno_avx2

    movl    $7, %eax
    xorl    %ecx, %ecx
    cpuid
    btl     $5, %ebx                /* AVX2 */
    jnc     .Lno_avx2

    movq    %rbp, %rdi
    popq    %rbp
    popq    %rbx
    jmp     .Lavx2

.Lno_avx2:
    movq    %rbp, %rdi
    popq    %rbp
    popq    %rbx
    jmp     .Lscalar_prologue

/* ===================== AVX2 path ===================== */
    .p2align 4
.Lavx2:
    vpbroadcastq    .LC_mask55(%rip), %ymm4   /* 0x5555... */
    vpbroadcastq    .LC_mask33(%rip), %ymm5   /* 0x3333... */
    vpbroadcastq    .LC_mask0f(%rip), %ymm6   /* 0x0f0f... */
    vpxor           %xmm7, %xmm7, %xmm7       /* zero */

    xorq    %rcx, %rcx                /* i = 0 */
    movq    %rdi, %r9
    andq    $-4, %r9                  /* n rounded down to multiple of 4 */

    .p2align 4
.Lloop4:
    vmovdqu (%rsi,%rcx,8), %ymm0

    /* x -= (x >> 1) & 0x5555... */
    vpsrlq  $1, %ymm0, %ymm1
    vpand   %ymm4, %ymm1, %ymm1
    vpsubq  %ymm1, %ymm0, %ymm0

    /* x = (x & 0x3333...) + ((x >> 2) & 0x3333...) */
    vpsrlq  $2, %ymm0, %ymm1
    vpand   %ymm5, %ymm0, %ymm0
    vpand   %ymm5, %ymm1, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0

    /* x = (x + (x >> 4)) & 0x0f0f... */
    vpsrlq  $4, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpand   %ymm6, %ymm0, %ymm0

    /* horizontal sum of the 8 bytes within each qword */
    vpsadbw %ymm7, %ymm0, %ymm0

    vmovdqu %ymm0, (%rdx,%rcx,8)

    addq    $4, %rcx
    cmpq    %r9, %rcx
    jb      .Lloop4

    vzeroupper

    /* fall through to scalar tail with i = rcx */
    cmpq    %rdi, %rcx
    jae     .Ldone
    jmp     .Lscalar_loop

/* ===================== scalar path ===================== */
    .p2align 4
.Lscalar_prologue:
    xorq    %rcx, %rcx

    .p2align 4
.Lscalar_loop:
    movq    (%rsi,%rcx,8), %rax

    /* x -= (x >> 1) & 0x5555555555555555 */
    movq    %rax, %r8
    shrq    $1, %r8
    movabsq $0x5555555555555555, %r10
    andq    %r10, %r8
    subq    %r8, %rax

    /* x = (x & 0x3333...) + ((x >> 2) & 0x3333...) */
    movabsq $0x3333333333333333, %r10
    movq    %rax, %r8
    shrq    $2, %r8
    andq    %r10, %rax
    andq    %r10, %r8
    addq    %r8, %rax

    /* x = (x + (x >> 4)) & 0x0f0f0f0f0f0f0f0f */
    movq    %rax, %r8
    shrq    $4, %r8
    addq    %r8, %rax
    movabsq $0x0f0f0f0f0f0f0f0f, %r10
    andq    %r10, %rax

    /* x = (x * 0x0101010101010101) >> 56 */
    movabsq $0x0101010101010101, %r10
    imulq   %r10, %rax
    shrq    $56, %rax

    movq    %rax, (%rdx,%rcx,8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lscalar_loop

.Ldone:
    ret

    .size   popcount, .-popcount

    .section .rodata
    .p2align 3
.LC_mask55:
    .quad   0x5555555555555555
.LC_mask33:
    .quad   0x3333333333333333
.LC_mask0f:
    .quad   0x0f0f0f0f0f0f0f0f

    .section .note.GNU-stack,"",@progbits
