/*  void popcount(long n, const unsigned long *a, long *counts)
 *
 *  GNU assembler, AT&T syntax, x86-64 Linux, System V AMD64 ABI.
 *  AVX2 SWAR bit count, 4 elements (32 bytes) per vector iteration,
 *  scalar SWAR handling of the final n & 3 elements.
 */

        .text
        .globl  popcount
        .type   popcount, @function
popcount:
        /* rdi = n, rsi = a, rdx = counts (all caller-saved) */
        movq    %rdi, %rcx
        shrq    $2, %rcx               /* rcx = floor(n/4): vector iterations */
        andq    $3, %rdi               /* rdi = n & 3:        scalar tail steps */

        /* constants (32-byte aligned) */
        vmovdqa k1(%rip), %ymm4        /* 0x5555555555555555 x 4 (64-bit lanes) */
        vmovdqa k2(%rip), %ymm5        /* 0x3333333333333333 x 4 */
        vmovdqa k3(%rip), %ymm6        /* 0x0F0F0F0F0F0F0F0F x 4 */
        vmovdqa k4(%rip), %ymm7        /* 0x00000000000000FF x 4 (keep low byte) */

        testq   %rcx, %rcx
        jz      .Ltail                 /* n = 1,2,3 -> vector loop skipped */

        .p2align 4
.Lvloop:
        vmovdqu (%rsi), %ymm0          /* V = a[4i..4i+3] (unaligned-safe load) */

        /* step 1: V -= (V >> 1) & K1   (each 2-bit field = popcount of 2 bits) */
        vpsrlq  $1, %ymm0, %ymm1
        vpand   %ymm4, %ymm1, %ymm1
        vpsubq  %ymm1, %ymm0, %ymm0

        /* step 2: V = (V & K2) + ((V >> 2) & K2)   (each nibble = 4-bit popcount) */
        vpsrlq  $2, %ymm0, %ymm1
        vpand   %ymm5, %ymm1, %ymm1
        vpand   %ymm5, %ymm0, %ymm2
        vpaddq  %ymm1, %ymm2, %ymm0

        /* step 3: V = (V + (V >> 4)) & K3   (each byte = 8-bit popcount, 0..8) */
        vpsrlq  $4, %ymm0, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0
        vpand   %ymm6, %ymm0, %ymm0

        /* step 4: reduce the 8 bytes of each 64-bit lane into its low byte.
         * All shifts/ups are lane-local (vpsrlq) and no byte ever overflows,
         * so the 64-bit adds are identical to byte-wise adds.  Chi of each lane
         * ends up holding the popcount of that element (0..64) in its low byte,
         * with partial sums in the upper bytes. */
        vpsrlq  $8, %ymm0, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0
        vpsrlq  $16, %ymm0, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0
        vpsrlq  $32, %ymm0, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0

        /* the 4 counts live in the low byte of each 64-bit lane already, so
         * clearing the rest of each lane yields exactly 4 zero-extended longs */
        vpand   %ymm7, %ymm0, %ymm0

        vmovdqu %ymm0, (%rdx)          /* counts[4i..4i+3] */

        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rcx
        jnz     .Lvloop

.Ltail:
        testq   %rdi, %rdi
        jz      .Ldone

        .p2align 4
.Lsloop:
        movq    (%rsi), %r8            /* x = v = a[j] */
        movq    k1(%rip), %r9
        movq    %r8, %rax
        shrq    $1, %rax
        andq    %r9, %rax
        subq    %rax, %r8              /* x -= (x >> 1) & K1 */

        movq    k2(%rip), %r9
        movq    %r8, %rax
        shrq    $2, %rax
        andq    %r9, %rax
        andq    %r9, %r8
        addq    %rax, %r8              /* x = (x & K2) + ((x >> 2) & K2) */

        movq    %r8, %rax
        shrq    $4, %rax
        addq    %rax, %r8
        movq    k3(%rip), %r9
        andq    %r9, %r8               /* x = (x + (x >> 4)) & K3 */

        movq    %r8, %rax
        shrq    $8, %rax
        addq    %rax, %r8
        movq    %r8, %rax
        shrq    $16, %rax
        addq    %rax, %r8
        movq    %r8, %rax
        shrq    $32, %rax
        addq    %rax, %r8              /* low byte of x = popcount(v) */

        movzbl  %r8b, %eax
        movq    %rax, (%rdx)           /* counts[j] = c */

        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lsloop

.Ldone:
        vzeroupper
        ret

        .size   popcount, .-popcount

        .section .rodata
        .p2align 5
k1:     .quad   0x5555555555555555, 0x5555555555555555
        .quad   0x5555555555555555, 0x5555555555555555
k2:     .quad   0x3333333333333333, 0x3333333333333333
        .quad   0x3333333333333333, 0x3333333333333333
k3:     .quad   0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F
        .quad   0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F
k4:     .quad   0x00000000000000FF, 0x00000000000000FF
        .quad   0x00000000000000FF, 0x00000000000000FF

        .section .note.GNU-stack,"",@progbits
