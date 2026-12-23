/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * System V AMD64: rdi = n, rsi = a, rdx = counts.
 *
 * Main loop (AVX2): 4 elements per iteration.
 *   Per 32-byte block: nibble-LUT popcount via vpshufb, then per-byte
 *   counts are summed per 8-byte group by vpsadbw against zero (each
 *   8-byte group is exactly one element), yielding four 64-bit counts.
 * Tail (n % 4 elements): scalar SWAR popcount, constant time.
 *
 * No external calls, no AVX-512, no POPCNT instruction.
 */

    .text
    .globl  popcount
    .type   popcount, @function
popcount:
    pushq   %rbx                    /* only callee-saved reg we use */

    /* Vector constants (both are 32-byte aligned in .rodata) */
    vmovdqa kmask0f(%rip), %ymm4    /* 0x0F in every byte            */
    vmovdqa klut(%rip),    %ymm5    /* popcount(nibble) in each lane */
    vpxor   %ymm6, %ymm6, %ymm6     /* zero for vpsadbw              */

    xorl    %eax, %eax              /* i = 0                          */
    movq    %rdi, %r8
    andq    $-4, %r8                /* r8 = vector end = n & -4       */

.Lvec_loop:
    cmpq    %r8, %rax               /* while (i < vec_end)            */
    jge     .Ltail_setup

    vmovdqu (%rsi,%rax,8), %ymm0    /* load a[i..i+3]                 */
    vpsrlw  $4, %ymm0, %ymm1
    vpand   %ymm4, %ymm1, %ymm1     /* high nibbles (shift then mask) */
    vpand   %ymm4, %ymm0, %ymm2     /* low nibbles                    */
    vpshufb %ymm1, %ymm5, %ymm1     /* popcount(high nibble) per byte */
    vpshufb %ymm2, %ymm5, %ymm2     /* popcount(low nibble)  per byte */
    vpaddb  %ymm1, %ymm2, %ymm3     /* per-byte counts, 0..8          */
    vpsadbw %ymm6, %ymm3, %ymm3     /* sum 8 bytes -> each qword lane */
    vmovdqu %ymm3, (%rdx,%rax,8)    /* store counts[i..i+3]           */

    addq    $4, %rax
    jmp     .Lvec_loop

.Ltail_setup:
    /* SWAR constants; r8 (vec end) is dead now */
    movabsq $0x5555555555555555, %rcx   /* M1 */
    movabsq $0x3333333333333333, %r8    /* M2 */
    movabsq $0x0F0F0F0F0F0F0F0F, %r11   /* M4 */
    movabsq $0x0101010101010101, %rbx   /* H  */

.Ltail_loop:
    cmpq    %rdi, %rax              /* while (i < n)                  */
    jge     .Ldone

    movq    (%rsi,%rax,8), %r9      /* x = a[i]                       */
    movq    %r9, %r10
    shrq    $1, %r10
    andq    %rcx, %r10
    subq    %r10, %r9               /* x -= (x >> 1) & M1             */
    movq    %r9, %r10
    shrq    $2, %r10
    andq    %r8, %r9
    andq    %r8, %r10
    addq    %r10, %r9               /* x = (x & M2) + ((x >> 2) & M2) */
    movq    %r9, %r10
    shrq    $4, %r10
    addq    %r10, %r9
    andq    %r11, %r9               /* x = (x + (x >> 4)) & M4        */
    imulq   %rbx, %r9               /* byte sums -> top byte          */
    shrq    $56, %r9
    movq    %r9, (%rdx,%rax,8)      /* counts[i] = popcount           */

    incq    %rax
    jmp     .Ltail_loop

.Ldone:
    vzeroupper
    popq    %rbx
    ret
    .size   popcount, .-popcount

/*
 * Read-only vector constants.
 */
    .section .rodata
    .p2align 5
kmask0f:
    .fill   32, 1, 0x0F
    .p2align 5
klut:
    /* popcounts of nibbles 0..15, duplicated in both 128-bit lanes
       because vpshufb is lane-local */
    .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

    .section .note.GNU-stack,"",@progbits
