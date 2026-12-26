/*
 * void prefix_sum(long n, const long *a, long *out);
 *
 * x86-64 System V, GNU as (AT&T), AVX2 allowed, no AVX-512, no calls.
 *
 * Strategy: 4-lane inclusive scan inside a YMM register (Hillis-Steele with
 * zero-filled lane shifts) + a broadcast scalar carry s. Blocks of 4 are
 * processed inside a 16-element unrolled loop, then a 4-element loop, then a
 * scalar tail of at most 3 elements. Unaligned loads/stores only.
 */

        .text

/* Block kernel: scan 4 longs at off(%rsi) into off(%rdx), carry in %ymm1
 * (all four lanes = s), carry updated to the last lane of the result.        */
        .macro  SCAN_KERNEL off
        vmovdqu  \off(%rsi), %ymm2           /* v  = [a0,a1,a2,a3]            */
        vpermq   $0x90, %ymm2, %ymm3         /*     -> [a0,a0,a1,a2]          */
        vpblendd $0x03, %ymm0, %ymm3, %ymm3  /*     -> [0 ,a0,a1,a2]          */
        vpaddq   %ymm3, %ymm2, %ymm4         /* s1 = [a0,a0+a1,a1+a2,a2+a3]   */
        vpermq   $0x40, %ymm4, %ymm3         /*     -> [.., .., s1_0, s1_1]   */
        vpblendd $0x0F, %ymm0, %ymm3, %ymm3  /*     -> [0 , 0 , s1_0, s1_1]   */
        vpaddq   %ymm3, %ymm4, %ymm5         /* p  = inclusive block prefix   */
        vpaddq   %ymm1, %ymm5, %ymm6         /* o  = p + carry                */
        vmovdqu  %ymm6, \off(%rdx)           /* store out[i..i+3]             */
        vpermpd  $0xFF, %ymm6, %ymm1         /* carry = o lane 3, broadcast   */
        .endm

        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 4
prefix_sum:
        vpxor   %ymm0, %ymm0, %ymm0          /* permanent zero                */
        xorl    %r9d, %r9d                    /* s = 0                         */
        vpbroadcastq %r9, %ymm1               /* carry broadcast               */
        /* rdi = remaining count, rsi = next a element, rdx = next out slot    */

        cmpq    $16, %rdi
        jb      .Lvec4

        .p2align 4
.Lloop16:                                    /* 16 elements per iteration     */
        SCAN_KERNEL 0x00
        SCAN_KERNEL 0x20
        SCAN_KERNEL 0x40
        SCAN_KERNEL 0x60
        addq    $0x80, %rsi
        addq    $0x80, %rdx
        subq    $16, %rdi
        cmpq    $16, %rdi
        jae     .Lloop16

.Lvec4:                                      /* 4 elements per iteration      */
        cmpq    $4, %rdi
        jb      .Lsync
        .p2align 4
.Lloop4:
        SCAN_KERNEL 0x00
        addq    $0x20, %rsi
        addq    $0x20, %rdx
        subq    $4, %rdi
        cmpq    $4, %rdi
        jae     .Lloop4

.Lsync:                                      /* pull carry back to GPR        */
        vmovq   %xmm1, %r9                    /* = s (0 if no vector ran)      */
        testq   %rdi, %rdi
        je      .Ldone

.Ltail:                                      /* 1..3 scalar elements          */
        movq    (%rsi), %rax
        addq    %rax, %r9
        movq    %r9, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jne     .Ltail

.Ldone:
        vzeroupper
        ret

        .size   prefix_sum, .-prefix_sum

        .section        .note.GNU-stack,"",@progbits
