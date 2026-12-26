/*
    sort8(long n, long *a)

    Sorts each group of 8 consecutive qwords of a[] (a has n elements,
    n is a positive multiple of 8) using the fixed 19-comparator sorting
    network NET, applied in place.

    GNU assembler, AT&T syntax, System V x86-64, Linux.
    Uses AVX2 only (no AVX-512, no legacy SSE).

    System V arguments: rdi = n, rsi = a.
    rdx = a + 8*n is the end sentinel (byte address one past the array).
    rsi is reused as the rolling group pointer (64 bytes per group);
    rdi is dead after the sentinel is computed.

    Per group:
      ymm0 = { v[0], v[1], v[2], v[3] }   (A: qword lanes 0..3)
      ymm1 = { v[4], v[5], v[6], v[7] }   (B: qword lanes 0..3)

    Each comparator (i, j) from NET is a fully unrolled 7-instruction block:
      ymm2 = broadcast v[i]   (vpermq)
      ymm3 = broadcast v[j]   (vpermq)
      ymm4 = mask (ymm2 > ymm3) signed per qword   (vpcmpgtq)
      ymm5 = mask ANDed with lane-i enable constant (vpand + SEL[i])
      ymm6 = mask ANDed with lane-j enable constant (vpand + SEL[j])
      home[i] lane i := v[j] iff mask (vpblendvb)
      home[j] lane j := v[i] iff mask (vpblendvb)
    The blend sources ymm2/ymm3 are never modified, so the block is valid
    whether both lanes live in ymm0, both in ymm1, or one in each.

    SEL0..SEL3 live in ymm8..ymm11.
*/

    .text
    .globl sort8
    .p2align 4
sort8:
    /* rdi = n, rsi = a (n is a positive multiple of 8) */
    lea     (%rsi,%rdi,8), %rdx          /* rdx = a + 8*n : end sentinel */

    /* Build constants in registers (no data section needed):
         ymm13 = 0, ymm12 = all ones,
         ymm8..ymm11 = SEL0..SEL3 (ones in exactly one 64-bit lane). */
    vpxor    %ymm13, %ymm13, %ymm13
    vpcmpeqd %ymm12, %ymm12, %ymm12
    vpblendd $0x03, %ymm12, %ymm13, %ymm8    /* SEL0: ones qword lane 0 */
    vpblendd $0x0C, %ymm12, %ymm13, %ymm9    /* SEL1: ones qword lane 1 */
    vpblendd $0x30, %ymm12, %ymm13, %ymm10   /* SEL2: ones qword lane 2 */
    vpblendd $0xC0, %ymm12, %ymm13, %ymm11   /* SEL3: ones qword lane 3 */

.Lloop:
    /* Load the 8 values of the current group (rsi = group address). */
    vmovdqu (%rsi), %ymm0                /* A = v[0..3] */
    vmovdqu 32(%rsi), %ymm1              /* B = v[4..7] */

    /* ---- comparator (0,1) : A lane0 vs A lane1 ---- */
    vpermq   $0x00, %ymm0, %ymm2         /* Xi = v[0] */
    vpermq   $0x55, %ymm0, %ymm3         /* Xj = v[1] */
    vpcmpgtq %ymm3, %ymm2, %ymm4         /* M = v[0] > v[1] */
    vpand    %ymm8, %ymm4, %ymm5         /* Mi: A lane0 */
    vpand    %ymm9, %ymm4, %ymm6         /* Mj: A lane1 */
    vpblendvb %ymm5, %ymm3, %ymm0, %ymm0 /* lane0 := v[1] if M */
    vpblendvb %ymm6, %ymm2, %ymm0, %ymm0 /* lane1 := v[0] if M */

    /* ---- comparator (2,3) : A lane2 vs A lane3 ---- */
    vpermq   $0xAA, %ymm0, %ymm2
    vpermq   $0xFF, %ymm0, %ymm3
    vpcmpgtq %ymm3, %ymm2, %ymm4
    vpand    %ymm10, %ymm4, %ymm5
    vpand    %ymm11, %ymm4, %ymm6
    vpblendvb %ymm5, %ymm3, %ymm0, %ymm0
    vpblendvb %ymm6, %ymm2, %ymm0, %ymm0

    /* ---- comparator (4,5) : B lane0 vs B lane1 ---- */
    vpermq   $0x00, %ymm1, %ymm2
    vpermq   $0x55, %ymm1, %ymm3
    vpcmpgtq %ymm3, %ymm2, %ymm4
    vpand    %ymm8, %ymm4, %ymm5
    vpand    %ymm9, %ymm4, %ymm6
    vpblendvb %ymm5, %ymm3, %ymm1, %ymm1
    vpblendvb %ymm6, %ymm2, %ymm1, %ymm1

    /* ---- comparator (6,7) : B lane2 vs B lane3 ---- */
    vpermq   $0xAA, %ymm1, %ymm2
    vpermq   $0xFF, %ymm1, %ymm3
    vpcmpgtq %ymm3, %ymm2, %ymm4
    vpand    %ymm10, %ymm4, %ymm5
    vpand    %ymm11, %ymm4, %ymm6
    vpblendvb %ymm5, %ymm3, %ymm1, %ymm1
    vpblendvb %ymm6, %ymm2, %ymm1, %ymm1

    /* ---- comparator (0,2) : A lane0 vs A lane2 ---- */
    vpermq   $0x00, %ymm0, %ymm2
    vpermq   $0xAA, %ymm0, %ymm3
    vpcmpgtq %ymm3, %ymm2, %ymm4
    vpand    %ymm8, %ymm4, %ymm5
    vpand    %ymm10, %ymm4, %ymm6
    vpblendvb %ymm5, %ymm3, %ymm0, %ymm0
    vpblendvb %ymm6, %ymm2, %ymm0, %ymm0

    /* ---- comparator (1,3) : A lane1 vs A lane3 ---- */
    vpermq   $0x55, %ymm0, %ymm2
    vpermq   $0xFF, %ymm0, %ymm3
    vpcmpgtq %ymm3, %ymm2, %ymm4
    vpand    %ymm9, %ymm4, %ymm5
    vpand    %ymm11, %ymm4, %ymm6
    vpblendvb %ymm5, %ymm3, %ymm0, %ymm0
    vpblendvb %ymm6, %ymm2, %ymm0, %ymm0

    /* ---- comparator (4,6) : B lane0 vs B lane2 ---- */
    vpermq   $0x00, %ymm1, %ymm2
    vpermq   $0xAA, %ymm1, %ymm3
    vpcmpgtq %ymm3, %ymm2, %ymm4
    vpand    %ymm8, %ymm4, %ymm5
    vpand    %ymm10, %ymm4, %ymm6
    vpblendvb %ymm5, %ymm3, %ymm1, %ymm1
    vpblendvb %ymm6, %ymm2, %ymm1, %ymm1

    /* ---- comparator (5,7) : B lane1 vs B lane3 ---- */
    vpermq   $0x55, %ymm1, %ymm2
    vpermq   $0xFF, %ymm1, %ymm3
    vpcmpgtq %ymm3, %ymm2, %ymm4
    vpand    %ymm9, %ymm4, %ymm5
    vpand    %ymm11, %ymm4, %ymm6
    vpblendvb %ymm5, %ymm3, %ymm1, %ymm1
    vpblendvb %ymm6, %ymm2, %ymm1, %ymm1

    /* ---- comparator (1,2) : A lane1 vs A lane2 ---- */
    vpermq   $0x55, %ymm0, %ymm2
    vpermq   $0xAA, %ymm0, %ymm3
    vpcmpgtq %ymm3, %ymm2, %ymm4
    vpand    %ymm9, %ymm4, %ymm5
    vpand    %ymm10, %ymm4, %ymm6
    vpblendvb %ymm5, %ymm3, %ymm0, %ymm0
    vpblendvb %ymm6, %ymm2, %ymm0, %ymm0

    /* ---- comparator (5,6) : B lane1 vs B lane2 ---- */
    vpermq   $0x55, %ymm1, %ymm2
    vpermq   $0xAA, %ymm1, %ymm3
    vpcmpgtq %ymm3, %ymm2, %ymm4
    vpand    %ymm9, %ymm4, %ymm5
    vpand    %ymm10, %ymm4, %ymm6
    vpblendvb %ymm5, %ymm3, %ymm1, %ymm1
    vpblendvb %ymm6, %ymm2, %ymm1, %ymm1

    /* ---- comparator (0,4) : A lane0 vs B lane0 ---- */
    vpermq   $0x00, %ymm0, %ymm2
    vpermq   $0x00, %ymm1, %ymm3
    vpcmpgtq %ymm3, %ymm2, %ymm4
    vpand    %ymm8, %ymm4, %ymm5         /* Mi: A lane0 */
    vpand    %ymm8, %ymm4, %ymm6         /* Mj: B lane0 */
    vpblendvb %ymm5, %ymm3, %ymm0, %ymm0 /* A lane0 := v[4] if M */
    vpblendvb %ymm6, %ymm2, %ymm1, %ymm1 /* B lane0 := v[0] if M */

    /* ---- comparator (3,7) : A lane3 vs B lane3 ---- */
    vpermq   $0xFF, %ymm0, %ymm2
    vpermq   $0xFF, %ymm1, %ymm3
    vpcmpgtq %ymm3, %ymm2, %ymm4
    vpand    %ymm11, %ymm4, %ymm5
    vpand    %ymm11, %ymm4, %ymm6
    vpblendvb %ymm5, %ymm3, %ymm0, %ymm0
    vpblendvb %ymm6, %ymm2, %ymm1, %ymm1

    /* ---- comparator (1,5) : A lane1 vs B lane1 ---- */
    vpermq   $0x55, %ymm0, %ymm2
    vpermq   $0x55, %ymm1, %ymm3
    vpcmpgtq %ymm3, %ymm2, %ymm4
    vpand    %ymm9, %ymm4, %ymm5
    vpand    %ymm9, %ymm4, %ymm6
    vpblendvb %ymm5, %ymm3, %ymm0, %ymm0
    vpblendvb %ymm6, %ymm2, %ymm1, %ymm1

    /* ---- comparator (2,6) : A lane2 vs B lane2 ---- */
    vpermq   $0xAA, %ymm0, %ymm2
    vpermq   $0xAA, %ymm1, %ymm3
    vpcmpgtq %ymm3, %ymm2, %ymm4
    vpand    %ymm10, %ymm4, %ymm5
    vpand    %ymm10, %ymm4, %ymm6
    vpblendvb %ymm5, %ymm3, %ymm0, %ymm0
    vpblendvb %ymm6, %ymm2, %ymm1, %ymm1

    /* ---- comparator (1,4) : A lane1 vs B lane0 ---- */
    vpermq   $0x55, %ymm0, %ymm2
    vpermq   $0x00, %ymm1, %ymm3
    vpcmpgtq %ymm3, %ymm2, %ymm4
    vpand    %ymm9, %ymm4, %ymm5
    vpand    %ymm8, %ymm4, %ymm6
    vpblendvb %ymm5, %ymm3, %ymm0, %ymm0
    vpblendvb %ymm6, %ymm2, %ymm1, %ymm1

    /* ---- comparator (3,6) : A lane3 vs B lane2 ---- */
    vpermq   $0xFF, %ymm0, %ymm2
    vpermq   $0xAA, %ymm1, %ymm3
    vpcmpgtq %ymm3, %ymm2, %ymm4
    vpand    %ymm11, %ymm4, %ymm5
    vpand    %ymm10, %ymm4, %ymm6
    vpblendvb %ymm5, %ymm3, %ymm0, %ymm0
    vpblendvb %ymm6, %ymm2, %ymm1, %ymm1

    /* ---- comparator (2,4) : A lane2 vs B lane0 ---- */
    vpermq   $0xAA, %ymm0, %ymm2
    vpermq   $0x00, %ymm1, %ymm3
    vpcmpgtq %ymm3, %ymm2, %ymm4
    vpand    %ymm10, %ymm4, %ymm5
    vpand    %ymm8, %ymm4, %ymm6
    vpblendvb %ymm5, %ymm3, %ymm0, %ymm0
    vpblendvb %ymm6, %ymm2, %ymm1, %ymm1

    /* ---- comparator (3,5) : A lane3 vs B lane1 ---- */
    vpermq   $0xFF, %ymm0, %ymm2
    vpermq   $0x55, %ymm1, %ymm3
    vpcmpgtq %ymm3, %ymm2, %ymm4
    vpand    %ymm11, %ymm4, %ymm5
    vpand    %ymm9, %ymm4, %ymm6
    vpblendvb %ymm5, %ymm3, %ymm0, %ymm0
    vpblendvb %ymm6, %ymm2, %ymm1, %ymm1

    /* ---- comparator (3,4) : A lane3 vs B lane0 ---- */
    vpermq   $0xFF, %ymm0, %ymm2
    vpermq   $0x00, %ymm1, %ymm3
    vpcmpgtq %ymm3, %ymm2, %ymm4
    vpand    %ymm11, %ymm4, %ymm5
    vpand    %ymm8, %ymm4, %ymm6
    vpblendvb %ymm5, %ymm3, %ymm0, %ymm0
    vpblendvb %ymm6, %ymm2, %ymm1, %ymm1

    /* Store the sorted group back, advance to the next group. */
    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)
    add     $64, %rsi
    cmp     %rdx, %rsi                   /* processed all groups? */
    jne     .Lloop

    vzeroupper
    ret
