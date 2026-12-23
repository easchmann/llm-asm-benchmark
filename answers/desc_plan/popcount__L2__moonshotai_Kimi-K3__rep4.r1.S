    .text
    .globl  popcount
    .type   popcount, @function

/* void popcount(long n, const unsigned long *a, long *counts)
 *   %rdi = n, %rsi = a, %rdx = counts
 * counts[i] = number of set bits in a[i], 0 <= i < n.
 * AVX2 nibble-LUT + vpsadbw; 256-bit main loop, 128/64-bit tail steps.
 * Leaf function: no stack use, only caller-saved registers touched. */
popcount:
    /* ----------------------------------------------------------------
       Build constants in registers (no .rodata needed):
         ymm1 = 0x0F in every byte                (nibble mask)
         ymm2 = nibble popcount LUT per 128-bit lane:
                index:  0 1 2 3 4 5 6 7 8 9 ... 15
                bytes:  0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
         ymm4 = 0                                 (vpsadbw operand)
       ---------------------------------------------------------------- */
    movabsq     $0x0F0F0F0F0F0F0F0F, %r8
    vmovq       %r8, %xmm1
    vpbroadcastq %xmm1, %ymm1

    movabsq     $0x0302020102010100, %r8     /* LUT bytes 0..7:  0,1,1,2,1,2,2,3 */
    vmovq       %r8, %xmm2
    movabsq     $0x0403030203020201, %r8     /* LUT bytes 8..15: 1,2,2,3,2,3,3,4 */
    vpinsrq     $1, %r8, %xmm2, %xmm2
    vinserti128 $1, %xmm2, %ymm2, %ymm2      /* duplicate LUT into both lanes    */

    vpxor       %xmm4, %xmm4, %xmm4

    /* rcx = nvec = n & -4 (elements handled by the 256-bit loop) */
    movq        %rdi, %rcx
    andq        $-4, %rcx
    xorl        %eax, %eax                   /* i = 0 */

    testq       %rcx, %rcx
    je          .Ltail

    /* ----------------------------------------------------------------
       Main loop: 4 elements per iteration
       ---------------------------------------------------------------- */
    .p2align 4
.Lloop:
    vmovdqu     (%rsi,%rax,8), %ymm0         /* a[i..i+3]               */
    vpand       %ymm1, %ymm0, %ymm3          /* low nibbles             */
    vpsrlw      $4, %ymm0, %ymm5
    vpand       %ymm1, %ymm5, %ymm5          /* high nibbles            */
    vpshufb     %ymm3, %ymm2, %ymm3          /* pc(low nibbles)         */
    vpshufb     %ymm5, %ymm2, %ymm5          /* pc(high nibbles)        */
    vpaddb      %ymm5, %ymm3, %ymm3          /* per-byte popcounts 0..8 */
    vpsadbw     %ymm4, %ymm3, %ymm3          /* per-qword sums   0..64  */
    vmovdqu     %ymm3, (%rdx,%rax,8)         /* counts[i..i+3]          */
    addq        $4, %rax
    cmpq        %rcx, %rax
    jb          .Lloop

    /* ----------------------------------------------------------------
       Tail: remaining n % 4 elements, i = nvec
       ---------------------------------------------------------------- */
.Ltail:
    testb       $2, %dil
    je          .Lone
    /* two-element step (128-bit pipeline, same constants) */
    vmovdqu     (%rsi,%rax,8), %xmm0         /* a[i..i+1]      */
    vpand       %xmm1, %xmm0, %xmm3
    vpsrlw      $4, %xmm0, %xmm5
    vpand       %xmm1, %xmm5, %xmm5
    vpshufb     %xmm3, %xmm2, %xmm3
    vpshufb     %xmm5, %xmm2, %xmm5
    vpaddb      %xmm5, %xmm3, %xmm3
    vpsadbw     %xmm4, %xmm3, %xmm3
    vmovdqu     %xmm3, (%rdx,%rax,8)         /* counts[i..i+1] */
    addq        $2, %rax

.Lone:
    testb       $1, %dil
    je          .Ldone
    /* one-element step (VEX vmovq zero-extends; only qword 0 stored) */
    vmovq       (%rsi,%rax,8), %xmm0         /* a[i]      */
    vpand       %xmm1, %xmm0, %xmm3
    vpsrlw      $4, %xmm0, %xmm5
    vpand       %xmm1, %xmm5, %xmm5
    vpshufb     %xmm3, %xmm2, %xmm3
    vpshufb     %xmm5, %xmm2, %xmm5
    vpaddb      %xmm5, %xmm3, %xmm3
    vpsadbw     %xmm4, %xmm3, %xmm3          /* qword 0 = count */
    vmovq       %xmm3, (%rdx,%rax,8)         /* counts[i] */

.Ldone:
    vzeroupper
    ret
    .size   popcount, .-popcount
    .section .note.GNU-stack,"",@progbits
