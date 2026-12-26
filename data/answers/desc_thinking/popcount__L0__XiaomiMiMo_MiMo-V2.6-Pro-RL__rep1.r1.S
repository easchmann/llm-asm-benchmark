/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * SysV AMD64:  rdi = n, rsi = a, rdx = counts
 *
 * Algorithm (n >= 1, arbitrary):
 *
 *   4 elements (32 bytes) per AVX2 iteration:
 *      - split each byte into low/high nibbles
 *      - VPSHUFB LUT:  dest[i] = lut[ctrl[i]]  (note: the LUT is the *source*
 *        operand of vpshufb, the nibbles are the *control* operand)
 *      - VPADDB        -> popcount of each byte (0..8)
 *      - VPSADBW x=0   -> sum of the 8 bytes of each 64-bit lane, i.e. the
 *                          popcount of each unsigned long, already in place
 *   2 elements (16 bytes) per SSE tail step, then
 *   1 element scalar ("v &= v - 1") tail step.
 *
 * No calls, no caller-saved non-standard state, unaligned accesses only.
 */

        .text
        .globl  popcount
        .type   popcount, @function
        .p2align 4

popcount:
        /* constants: ymm5 = nibble popcount LUT, ymm4 = 0x0F mask, ymm6 = 0 */
        vmovdqu .Llut(%rip),     %ymm5
        vmovdqu .Lmask0f(%rip),  %ymm4
        vpxor   %ymm6, %ymm6, %ymm6

        cmpq    $4, %rdi
        jb      .Lrest                  /* n < 4: only tail paths */

        .p2align 4
.Lmain:
        vmovdqu (%rsi), %ymm0           /* a[i..i+3]                       */
        vpsrlq  $4, %ymm0, %ymm1        /* high nibbles (per byte)         */
        vpand   %ymm4, %ymm0, %ymm0     /* low  nibbles                    */
        vpand   %ymm4, %ymm1, %ymm1     /* high nibbles masked clean       */

        /* LUT look-up: control = nibbles, source = table  (order matters!) */
        vpshufb %ymm0, %ymm5, %ymm0     /* popcount of each low  nibble    */
        vpshufb %ymm1, %ymm5, %ymm1     /* popcount of each high nibble    */

        vpaddb  %ymm0, %ymm1, %ymm0     /* popcount of each byte, 0..8     */
        vpsadbw %ymm6, %ymm0, %ymm0     /* sum 8 bytes of each 64-bit lane */

        vmovdqu %ymm0, (%rdx)           /* counts[i..i+3]                  */
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rdi
        cmpq    $4, %rdi
        jae     .Lmain

        /* rdi = number of elements left, 0..3 */
.Lrest:
        cmpq    $2, %rdi
        jb      .Lsingle

        .p2align 4
.Lpair:                                 /* 2 elements at a time            */
        vmovdqu (%rsi), %xmm0
        vpsrlq  $4, %xmm0, %xmm1
        vpand   %xmm4, %xmm0, %xmm0
        vpand   %xmm4, %xmm1, %xmm1
        vpshufb %xmm0, %xmm5, %xmm0     /* control = nibbles, src = LUT    */
        vpshufb %xmm1, %xmm5, %xmm1
        vpaddb  %xmm0, %xmm1, %xmm0
        vpsadbw %xmm6, %xmm0, %xmm0
        vmovdqu %xmm0, (%rdx)           /* counts[i], counts[i+1]          */
        addq    $16, %rsi
        addq    $16, %rdx
        subq    $2, %rdi
        cmpq    $2, %rdi
        jae     .Lpair

        /* possible last element (rdi == 0 or 1) */
.Lsingle:
        testq   %rdi, %rdi
        je      .Ldone
        movq    (%rsi), %rax            /* v = a[i]                        */
        xorl    %ecx, %ecx              /* c = 0                           */
        testq   %rax, %rax
        je      .Lkdone
        .p2align 4
.Lkern:
        incq    %rcx                    /* c++                             */
        leaq    -1(%rax), %r8
        andq    %r8, %rax               /* v &= v - 1                      */
        jne     .Lkern
.Lkdone:
        movq    %rcx, (%rdx)            /* counts[i] = c                   */

.Ldone:
        vzeroupper
        ret

        .size   popcount, .-popcount

        .section .rodata
        .p2align 5
.Llut:                                  /* popcount of nibbles 0..15,
                                           once per 128-bit lane of a ymm */
        .byte   0,1,1,2, 1,2,2,3, 1,2,2,3, 2,3,3,4
        .byte   0,1,1,2, 1,2,2,3, 1,2,2,3, 2,3,3,4
.Lmask0f:
        .quad   0x0F0F0F0F0F0F0F0F
        .quad   0x0F0F0F0F0F0F0F0F
        .quad   0x0F0F0F0F0F0F0F0F
        .quad   0x0F0F0F0F0F0F0F0F

        .section .note.GNU-stack,"",@progbits
