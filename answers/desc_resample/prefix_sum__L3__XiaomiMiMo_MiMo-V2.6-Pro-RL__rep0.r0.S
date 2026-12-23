/*  void prefix_sum(long n, const long *a, long *out)
 *
 *  System V AMD64 ABI:  rdi = n, rsi = a, rdx = out
 *  out[i] = a[0] + a[1] + ... + a[i]      (64-bit signed longs)
 *
 *  AVX2 implementation: inclusive scan of blocks of four longs, with the
 *  running total carried in ymm4 (broadcast to all lanes).  Between zero
 *  and three trailing elements are finished with scalar code.
 */

    .text

    /* Inclusive scan of one block of four 64-bit elements.
       Reads  \off(%rsi,%rcx,8)  = (e0, e1, e2, e3),
       writes \off(%rdx,%rcx,8)  = (e0, e0+e1, e0+e1+e2, e0+e1+e2+e3) + carry
       and leaves the new carry broadcast in ymm4.                          */
    .macro  scan4    off=0
    vmovdqu      \off(%rsi,%rcx,8), %ymm0
    vpslldq      $8, %ymm0, %ymm1            /* (0, e0, 0, e2)            */
    vpaddq       %ymm1, %ymm0, %ymm0         /* (e0, e0+e1, e2, e2+e3)    */
    vpunpckhqdq  %xmm0, %xmm0, %xmm1         /* (s1, s1)                  */
    vextracti128 $1, %ymm0, %xmm2            /* (e2, e2+e3)               */
    vpaddq       %xmm1, %xmm2, %xmm2         /* (e2+s1, e2+e3+s1)         */
    vinserti128  $1, %xmm2, %ymm0, %ymm0     /* full scan of the block    */
    vpaddq       %ymm4, %ymm0, %ymm0         /* add running carry         */
    vmovdqu      %ymm0, \off(%rdx,%rcx,8)
    vpermq       $0xFF, %ymm0, %ymm4         /* new carry, broadcast      */
    .endm

    .globl  prefix_sum
    .type   prefix_sum, @function
    .p2align 4
prefix_sum:
    movq        %rdi, %r11              /* r11 = n                        */
    xorl        %ecx, %ecx              /* rcx  = i = 0                   */
    vpxor       %ymm4, %ymm4, %ymm4     /* carry = 0                      */

    movq        %r11, %r9
    andq        $-8, %r9                /* limit for the 8-element loop   */
    cmpq        %r9, %rcx
    jae         .Lblock4

    .p2align 4
.Lloop8:
    scan4       0
    scan4       32
    addq        $8, %rcx
    cmpq        %r9, %rcx
    jb          .Lloop8

.Lblock4:
    movq        %r11, %r10
    andq        $4, %r10                /* one final AVX2 block left?     */
    jz          .Ltail
    scan4       0
    addq        $4, %rcx

.Ltail:                                 /* 0..3 remaining elements        */
    cmpq        %r11, %rcx
    jae         .Ldone
    vmovq       %xmm4, %rax             /* scalar carry                   */
.Lloop1:
    addq        (%rsi,%rcx,8), %rax
    movq        %rax, (%rdx,%rcx,8)
    addq        $1, %rcx
    cmpq        %r11, %rcx
    jb          .Lloop1

.Ldone:
    vzeroupper
    ret
    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
