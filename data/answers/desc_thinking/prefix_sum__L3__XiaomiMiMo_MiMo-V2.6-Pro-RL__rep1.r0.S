/* void prefix_sum(long n, const long *a, long *out);
 *
 * SysV x86-64:  rdi = n, rsi = a, rdx = out
 * Only caller-saved registers are used.
 *
 * Vector part: 4 elements per iteration (ymm).
 *   lane-wise one-element shift + add  ->  [a0,a0+a1,a2,a2+a3]
 *   cross-lane fix-up (add a0+a1 to elements 2 and 3) -> block inclusive scan
 *   add broadcast of running sum in every lane -> store
 *   new running sum = out[i+3] (broadcast into all 4 lanes again)
 * Scalar tail: 0..3 elements.
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function

        .p2align 4
prefix_sum:
        vmovdqu .Lmask(%rip), %ymm3      /* [ 0  0 -1 -1 ] fix-up mask       */
        vpxor   %ymm4, %ymm4, %ymm4      /* running sum, broadcast: 4 x 0    */
        xorl    %eax, %eax               /* i = 0 done elements              */
        movq    %rdi, %rcx               /* remaining                        */

        .p2align 4
.Lloop4:
        cmpq    $4, %rcx
        jb      .Ltail

        vmovdqu (%rsi,%rax,8), %ymm0     /* [a0 a1 a2 a3]                    */
        vpslldq $8, %ymm0, %ymm1         /* [ 0 a0  0 a2]  (per 128-bit lane)*/
        vpaddq  %ymm1, %ymm0, %ymm0      /* [a0 a0+a1 a2 a2+a3]              */
        vpermq  $0x55, %ymm0, %ymm2      /* 4 copies of (a0+a1)              */
        vpand   %ymm3, %ymm2, %ymm2      /* [ 0 0 a0+a1 a0+a1]               */
        vpaddq  %ymm2, %ymm0, %ymm0      /* inclusive scan of the block      */
        vpaddq  %ymm4, %ymm0, %ymm0      /* + running sum (all 4 lanes)      */
        vmovdqu %ymm0, (%rdx,%rax,8)     /* out[i..i+3]                      */
        vpermq  $0xFF, %ymm0, %ymm4      /* 4 copies of new running sum      */

        addq    $4, %rax
        subq    $4, %rcx
        jmp     .Lloop4

.Ltail:
        vmovq   %xmm4, %r8               /* scalar running sum               */
        testq   %rcx, %rcx
        je      .Ldone
.Ltailloop:
        movq    (%rsi,%rax,8), %r9
        addq    %r8, %r9
        movq    %r9, (%rdx,%rax,8)
        movq    %r9, %r8
        addq    $1, %rax
        subq    $1, %rcx
        jne     .Ltailloop

.Ldone:
        vzeroupper
        ret

        .size   prefix_sum, .-prefix_sum

        .section .rodata
        .align 32
.Lmask:
        .quad   0, 0, -1, -1

        .section .note.GNU-stack,"",@progbits
