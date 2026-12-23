/*
 * void prefix_sum(long n, const long *a, long *out);
 *
 *   out[i] = a[0] + a[1] + ... + a[i]      for 0 <= i < n
 *
 * x86-64, System V ABI, GNU assembler (AT&T syntax), AVX2 used.
 *
 * Strategy: 4-lane vector prefixes inside 256-bit registers, combined with a
 * running scalar carry. The inner 4-lane prefix is two shuffle/add steps (the
 * classic Hillis-Steele style shift) using vpermq to move lanes and masks to
 * zero the lanes that are shifted in.
 *
 *   x     = [x0, x1, x2, x3]
 *   x+t   = [x0, x0+x1, x1+x2, x2+x3]
 *   +u    = [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]
 *
 * Registers:
 *   %rdi = n, %rsi = a, %rdx = out, %rcx = elements remaining,
 *   %r8  = running carry (sum of all elements before the current block).
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function

/*
 * PREFIX4 \src, \tmp0, \tmp1
 *   Inclusive prefix sum of the four int64 lanes of \src (in place).
 *   Requires %ymm10 = {0,-1,-1,-1}, %ymm11 = {0,0,-1,-1}.
 */
        .macro  PREFIX4  src, tmp0, tmp1
        vpermq  $0x93, \src, \tmp0         /* [x3,x0,x1,x2]                     */
        vpand   %ymm10, \tmp0, \tmp0       /* [0 ,x0,x1,x2]                     */
        vpaddq  \tmp0, \src, \tmp1         /* [x0, x0+x1, x1+x2, x2+x3]         */
        vpermq  $0x40, \tmp1, \tmp0        /* [.., .., y0, y1]                  */
        vpand   %ymm11, \tmp0, \tmp0       /* [0 , 0 , y0, y1]                  */
        vpaddq  \tmp0, \tmp1, \src         /* full 4-lane inclusive prefix      */
        .endm

        .p2align 4
prefix_sum:
        testq   %rdi, %rdi
        jle     .Ldone                     /* n <= 0 : nothing to do            */

        xorq    %r8, %r8                   /* carry = 0                         */
        movq    %rdi, %rcx                 /* remaining = n                     */

        vmovdqa .Lmask1(%rip), %ymm10      /* {0,-1,-1,-1}                      */
        vmovdqa .Lmask2(%rip), %ymm11      /* {0,0,-1,-1}                       */

        cmpq    $8, %rcx
        jb      .Lchk4

        .p2align 4
.Lloop8:                                   /* ---- 8 elements per iteration ---- */
        vmovdqu (%rsi), %ymm0              /* x0 = a[i .. i+3]                  */
        vmovdqu 32(%rsi), %ymm1            /* x1 = a[i+4 .. i+7]                */
        PREFIX4 %ymm0, %ymm2, %ymm3        /* p0 = local prefix of first 4      */
        PREFIX4 %ymm1, %ymm2, %ymm3        /* p1 = local prefix of next  4      */

        vextracti128 $1, %ymm0, %xmm2      /* lane 3 (sum of first 4) -> %r9    */
        vpextrq $1, %xmm2, %r9

        vpbroadcastq %r9, %ymm2            /* propagate block-0 sum into block 1*/
        vpaddq  %ymm2, %ymm1, %ymm1

        vpbroadcastq %r8, %ymm2            /* add the running carry             */
        vpaddq  %ymm2, %ymm0, %ymm0
        vpaddq  %ymm2, %ymm1, %ymm1

        vmovdqu %ymm0, (%rdx)
        vmovdqu %ymm1, 32(%rdx)

        vextracti128 $1, %ymm1, %xmm2      /* new carry = p1 lane 3             */
        vpextrq $1, %xmm2, %r8

        addq    $64, %rsi
        addq    $64, %rdx
        subq    $8, %rcx
        cmpq    $8, %rcx
        jae     .Lloop8

.Lchk4:
        cmpq    $4, %rcx
        jb      .Ltail

        .p2align 4
.Lloop4:                                   /* ---- 4 elements per iteration ---- */
        vmovdqu (%rsi), %ymm0
        PREFIX4 %ymm0, %ymm2, %ymm3
        vpbroadcastq %r8, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0
        vmovdqu %ymm0, (%rdx)
        vextracti128 $1, %ymm0, %xmm1
        vpextrq $1, %xmm1, %r8             /* carry = sum of the 4 + old carry  */

        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .Lloop4

.Ltail:                                    /* ---- 0..3 leftover elements ----- */
        testq   %rcx, %rcx
        je      .Ldone
.Lscalar:
        movq    (%rsi), %rax
        addq    %rax, %r8
        movq    %r8, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jne     .Lscalar

.Ldone:
        vzeroupper
        ret
        .size   prefix_sum, .-prefix_sum

/* ---- shuffle masks used by PREFIX4 ---- */
        .section .rodata
        .p2align 5
.Lmask1:
        .quad   0, -1, -1, -1
.Lmask2:
        .quad   0, 0, -1, -1

        .section .note.GNU-stack,"",@progbits
