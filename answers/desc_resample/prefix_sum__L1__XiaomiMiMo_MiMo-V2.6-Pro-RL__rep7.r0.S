/*  void prefix_sum(long n, const long *a, long *out)

    out[i] = a[0] + a[1] + ... + a[i]     (inclusive prefix sum)

    System V AMD64:  rdi = n, rsi = a, rdx = out
    Uses only caller-saved registers (rax, rcx and ymm0..ymm4,9,10).
*/

        .text
        .p2align 5
        .globl  prefix_sum
        .type   prefix_sum, @function

/*  EMIT_QUAD: take the 4 longs at offset `off` from %rsi, write their
    inclusive prefix sum (already offset by the running total held in %ymm4)
    to the corresponding 4 slots at %rdx, and add these 4 values to the local
    accumulator %ymm3.

    Inputs:
        %ymm4  = s  (all four 64-bit lanes hold the running total)
        %ymm3  = sum of all values before this quad inside the current block
        %ymm9  = [ 0, -1, -1, -1 ]
        %ymm10 = [ 0,  0, -1, -1 ]
*/
        .macro EMIT_QUAD off
        vmovdqu  \off(%rsi), %ymm0          /* [x0,x1,x2,x3]                */
        vpermq   $0x93, %ymm0, %ymm1        /* [x3,x0,x1,x2]                */
        vpand    %ymm9, %ymm1, %ymm1        /* [ 0,x0,x1,x2]                */
        vpaddq   %ymm1, %ymm0, %ymm0        /* [x0,x0+x1,x1+x2,x2+x3]       */
        vpermq   $0x40, %ymm0, %ymm1        /* [v0,v0,v0,v1]                */
        vpand    %ymm10, %ymm1, %ymm1       /* [ 0, 0,v0,v1]                */
        vpaddq   %ymm1, %ymm0, %ymm0        /* w = intra-quad prefix sums   */
        vpaddq   %ymm3, %ymm4, %ymm2        /* base = s + local sum         */
        vpaddq   %ymm2, %ymm0, %ymm2        /* absolute prefix sums         */
        vmovdqu  %ymm2, \off(%rdx)          /* out[] = ...                  */
        vpermq   $0xff, %ymm0, %ymm1        /* total of the 4 values        */
        vpaddq   %ymm1, %ymm3, %ymm3        /* extend local sum             */
        .endm

prefix_sum:
        vmovdqu  .Lmsk1(%rip), %ymm9        /* [ 0,-1,-1,-1]                */
        vmovdqu  .Lmsk2(%rip), %ymm10       /* [ 0, 0,-1,-1]                */
        vpxor    %ymm4, %ymm4, %ymm4        /* s = 0                        */

        movq     %rdi, %rcx
        shrq     $4, %rcx                   /* rcx = n / 16                 */
        jz       .Lrest16

        .p2align 4
.Lloop16:                                   /* 16 elements per iteration    */
        vpxor    %ymm3, %ymm3, %ymm3        /* local sum inside the block   */
        EMIT_QUAD 0
        EMIT_QUAD 32
        EMIT_QUAD 64
        EMIT_QUAD 96
        vpaddq   %ymm3, %ymm4, %ymm4        /* s <- s + total of the block  */
        addq     $128, %rsi
        addq     $128, %rdx
        decq     %rcx
        jnz      .Lloop16

.Lrest16:                                   /* n % 16 elements to deal with */
        movq     %rdi, %rcx
        andq     $15, %rcx
        shrq     $2, %rcx                   /* full quads left (0..3)       */
        jz       .Lrest4

        .p2align 4
.Lloop4:                                    /* 4 elements per iteration     */
        vmovdqu  (%rsi), %ymm0
        vpermq   $0x93, %ymm0, %ymm1
        vpand    %ymm9, %ymm1, %ymm1
        vpaddq   %ymm1, %ymm0, %ymm0
        vpermq   $0x40, %ymm0, %ymm1
        vpand    %ymm10, %ymm1, %ymm1
        vpaddq   %ymm1, %ymm0, %ymm0        /* w = intra-vector prefix       */
        vpaddq   %ymm4, %ymm0, %ymm2        /* absolute prefix sums          */
        vmovdqu  %ymm2, (%rdx)
        vpermq   $0xff, %ymm0, %ymm1        /* total of these 4 values       */
        vpaddq   %ymm1, %ymm4, %ymm4        /* s <- s + total                */
        addq     $32, %rsi
        addq     $32, %rdx
        decq     %rcx
        jnz      .Lloop4

.Lrest4:                                    /* 0..3 leftover elements        */
        movq     %rdi, %rcx
        andq     $3, %rcx
        jz       .Ldone
        movq     %xmm4, %rax                /* current running sum           */
.Lloop1:
        addq     (%rsi), %rax
        movq     %rax, (%rdx)
        addq     $8, %rsi
        addq     $8, %rdx
        decq     %rcx
        jnz      .Lloop1

.Ldone:
        vzeroupper
        ret
        .size   prefix_sum, .-prefix_sum

        .section .rodata
        .balign 32
.Lmsk1: .quad 0, -1, -1, -1
.Lmsk2: .quad 0,  0, -1, -1

        .section .note.GNU-stack,"",@progbits
