/*  sort8.S -- Sort each consecutive group of 8 longs of a[] into ascending order, in place.
 *
 *  void sort8(long n, long *a)
 *  GNU assembler (AT&T syntax), x86-64 Linux, System V ABI.  AVX2 only, no AVX-512.
 *  No calls, no stack frame, no callee-saved registers touched.
 *
 *  Register usage:
 *    RDI  : n (consumed at entry)
 *    RSI  : moving group cursor (byte address of current group)
 *    RAX  : one-past-the-end address  a + 8*n
 *    YMM0 : group elements 0..3   (qword lane i = element i)
 *    YMM1 : group elements 4..7   (qword lane i = element i+4)
 *    YMM2 : permuted "partner" vector P
 *    YMM3 : X = A ^ P
 *    YMM4 : compare mask M = (A > P) per qword (from vpcmpgtq)
 *    YMM5 : direction-corrected mask C
 *    YMM6 : T = X & C scratch
 *    YMM8..YMM13 : loop-invariant per-stage direction constants
 *
 *  Compact form of a compare-exchange, using only commutative bitwise ops
 *  (so operand order can never change the result):
 *      X = A ^ P                (vpxor)
 *      M = A > P  per qword     (vpcmpgtq; all-ones / all-zero lanes)
 *      C = M ^ K                (K = per-qword direction constant, see below)
 *      T = X & C                (vpand)
 *      R = A ^ T                == (C ? P : A) per qword, i.e. data replaced by
 *                                   its partner exactly where C is set.
 *  Since P ^ A = X, "R = A ^ (X & C)" is exactly the lane-wise selection.
 *  For a signed pair {a_lower, a_upper} (P_j is the pair partner of lane j),
 *  M_l = (a_l > a_u) at the lower lane and M_u = (a_u > a_l) at the upper:
 *      ascending  pair: lower lane must become min => select P when M_l=1 => K_l=0,
 *                       upper lane must become max => select P when M_u=0 => K_u=1.
 *      descending pair: lower lane must become max => select P when M_l=0 => K_l=1,
 *                       upper lane must become min => select P when M_u=1 => K_u=0.
 *  The cross-vector stage pairs lane i of A with lane i of B (A[i] is always
 *  the lower index): A' = A ^ ((A^B) & (A>B)) = min(A,B),
 *                     B' = B ^ ((A^B) & (A>B)) = max(A,B).  No permute needed.
 *
 *  Every compare-exchange keeps each element at its original qword lane index,
 *  so YMM0 always holds elements 0..3 and YMM1 elements 4..7; no final
 *  unpermute is needed and storing the two registers back is sufficient.
 *
 *  Bitonic network for 8 lanes:
 *    S1: (0,1)asc (2,3)desc | (4,5)desc (6,7)asc     stride 1, in-register
 *    S2: (0,2)asc (1,3)asc  | (4,6)desc (5,7)desc    stride 2, in-register
 *    S3: (0,1)asc (2,3)asc  | (4,5)desc (6,7)desc    stride 1, in-register
 *    S4: (0,4) (1,5) (2,6) (3,7)  all asc            cross-register
 *    S5: (0,2)asc (1,3)asc  | (4,6)asc (5,7)asc      stride 2, in-register
 *    S6: (0,1)asc (2,3)asc  | (4,5)asc (6,7)asc      stride 1, in-register
 *
 *  Direction constants (per-qword K, lower lanes marked 0/1 for asc/desc):
 *    S1A (0,1)asc (2,3)desc -> K1  = (0,1,1,0)   S1B -> K1C = (1,0,0,1)
 *    S2A asc, lower lanes 0,1 -> K2  = (0,0,1,1) S2B desc -> K2C = (1,1,0,0)
 *    S3A asc, stride1     -> K3  = (0,1,0,1)   S3B desc -> K3C = (1,0,1,0)
 *    S4 handled asymmetrically (A' = min, B' = max), no constant.
 *    S5A asc, lower lanes 0,1 -> K2   S5B asc, lower lanes 0,1 -> K2
 *    S6A asc, stride1     -> K3   S6B asc, stride1     -> K3
 */

    .text
    .globl  sort8
    .type   sort8, @function
    .align  16
sort8:
    /* rdi = n, rsi = a.  rax = a + 8*n : one-past-the-end byte address. */
    leaq    (%rsi,%rdi,8), %rax

    /* Hoist the loop-invariant direction masks into registers. */
    vmovdqu .LK1(%rip), %ymm8               /* (0,1,1,0) : ascending pairs (0,1),(2,3) */
    vmovdqu .LK1C(%rip), %ymm9              /* (1,0,0,1) : descending pairs (0,1),(2,3) */
    vmovdqu .LK2(%rip), %ymm10              /* (0,0,1,1) : ascending pairs (0,2),(1,3) */
    vmovdqu .LK2C(%rip), %ymm11             /* (1,1,0,0) : descending pairs (0,2),(1,3) */
    vmovdqu .LK3(%rip), %ymm12              /* (0,1,0,1) : ascending pairs (0,1),(2,3) */
    vmovdqu .LK3C(%rip), %ymm13             /* (1,0,1,0) : descending pairs (0,1),(2,3) */

    jmp     .Ltest

    .p2align 5
.Lloop:
    /* Load one group: elements 0..3 -> ymm0, elements 4..7 -> ymm1. */
    vmovdqu         (%rsi), %ymm0
    vmovdqu         32(%rsi), %ymm1

    /* ---- Stage 1, A: (0,1) asc, (2,3) desc.  Partner = swap adjacent qwords. */
    vpshufd         $0xB1, %ymm0, %ymm2
    vpxor           %ymm2, %ymm0, %ymm3             /* X = A ^ P   */
    vpcmpgtq        %ymm2, %ymm0, %ymm4             /* M = A > P   */
    vpxor           %ymm8, %ymm4, %ymm5             /* C = M ^ K1  */
    vpand           %ymm3, %ymm5, %ymm6             /* T = X & C   */
    vpxor           %ymm6, %ymm0, %ymm0             /* A updated   */

    /* ---- Stage 1, B: (4,5) desc, (6,7) asc. */
    vpshufd         $0xB1, %ymm1, %ymm2
    vpxor           %ymm2, %ymm1, %ymm3
    vpcmpgtq        %ymm2, %ymm1, %ymm4
    vpxor           %ymm9, %ymm4, %ymm5             /* C = M ^ K1C */
    vpand           %ymm3, %ymm5, %ymm6
    vpxor           %ymm6, %ymm1, %ymm1

    /* ---- Stage 2, A: (0,2) asc, (1,3) asc.  Partner = swap 128-bit halves. */
    vperm2i128      $0x01, %ymm0, %ymm0, %ymm2
    vpxor           %ymm2, %ymm0, %ymm3
    vpcmpgtq        %ymm2, %ymm0, %ymm4
    vpxor           %ymm10, %ymm4, %ymm5            /* C = M ^ K2  */
    vpand           %ymm3, %ymm5, %ymm6
    vpxor           %ymm6, %ymm0, %ymm0

    /* ---- Stage 2, B: (4,6) desc, (5,7) desc. */
    vperm2i128      $0x01, %ymm1, %ymm1, %ymm2
    vpxor           %ymm2, %ymm1, %ymm3
    vpcmpgtq        %ymm2, %ymm1, %ymm4
    vpxor           %ymm11, %ymm4, %ymm5            /* C = M ^ K2C */
    vpand           %ymm3, %ymm5, %ymm6
    vpxor           %ymm6, %ymm1, %ymm1

    /* ---- Stage 3, A: (0,1) asc, (2,3) asc.  Partner = swap adjacent qwords. */
    vpshufd         $0xB1, %ymm0, %ymm2
    vpxor           %ymm2, %ymm0, %ymm3
    vpcmpgtq        %ymm2, %ymm0, %ymm4
    vpxor           %ymm12, %ymm4, %ymm5            /* C = M ^ K3  */
    vpand           %ymm3, %ymm5, %ymm6
    vpxor           %ymm6, %ymm0, %ymm0

    /* ---- Stage 3, B: (4,5) desc, (6,7) desc. */
    vpshufd         $0xB1, %ymm1, %ymm2
    vpxor           %ymm2, %ymm1, %ymm3
    vpcmpgtq        %ymm2, %ymm1, %ymm4
    vpxor           %ymm13, %ymm4, %ymm5            /* C = M ^ K3C */
    vpand           %ymm3, %ymm5, %ymm6
    vpxor           %ymm6, %ymm1, %ymm1

    /* ---- Stage 4: cross-register, lane i of A pairs with lane i of B, asc.
     *      A' = min(A,B) = A ^ ((A^B) & (A>B));  B' = max(A,B) = B ^ same.
     */
    vpxor           %ymm1, %ymm0, %ymm2             /* X = A ^ B   */
    vpcmpgtq        %ymm1, %ymm0, %ymm3             /* M = A > B   */
    vpand           %ymm2, %ymm3, %ymm4             /* T = X & M   */
    vpxor           %ymm4, %ymm0, %ymm0             /* A' = min    */
    vpxor           %ymm4, %ymm1, %ymm1             /* B' = max    */

    /* ---- Stage 5, A: (0,2) asc, (1,3) asc. */
    vperm2i128      $0x01, %ymm0, %ymm0, %ymm2
    vpxor           %ymm2, %ymm0, %ymm3
    vpcmpgtq        %ymm2, %ymm0, %ymm4
    vpxor           %ymm10, %ymm4, %ymm5            /* C = M ^ K2  */
    vpand           %ymm3, %ymm5, %ymm6
    vpxor           %ymm6, %ymm0, %ymm0

    /* ---- Stage 5, B: (4,6) asc, (5,7) asc. */
    vperm2i128      $0x01, %ymm1, %ymm1, %ymm2
    vpxor           %ymm2, %ymm1, %ymm3
    vpcmpgtq        %ymm2, %ymm1, %ymm4
    vpxor           %ymm10, %ymm4, %ymm5            /* C = M ^ K2  */
    vpand           %ymm3, %ymm5, %ymm6
    vpxor           %ymm6, %ymm1, %ymm1

    /* ---- Stage 6, A: (0,1) asc, (2,3) asc. */
    vpshufd         $0xB1, %ymm0, %ymm2
    vpxor           %ymm2, %ymm0, %ymm3
    vpcmpgtq        %ymm2, %ymm0, %ymm4
    vpxor           %ymm12, %ymm4, %ymm5            /* C = M ^ K3  */
    vpand           %ymm3, %ymm5, %ymm6
    vpxor           %ymm6, %ymm0, %ymm0

    /* ---- Stage 6, B: (4,5) asc, (6,7) asc. */
    vpshufd         $0xB1, %ymm1, %ymm2
    vpxor           %ymm2, %ymm1, %ymm3
    vpcmpgtq        %ymm2, %ymm1, %ymm4
    vpxor           %ymm12, %ymm4, %ymm5            /* C = M ^ K3  */
    vpand           %ymm3, %ymm5, %ymm6
    vpxor           %ymm6, %ymm1, %ymm1

    /* Store group back and advance to the next group. */
    vmovdqu         %ymm0, (%rsi)
    vmovdqu         %ymm1, 32(%rsi)
    addq            $64, %rsi

.Ltest:
    cmpq            %rax, %rsi
    jb              .Lloop                          /* while rsi < a + 8*n */

    vzeroupper
    ret
    .size   sort8, .-sort8

/* ------------------------------------------------------------------ */
/* Direction constants.  Each .quad is a full 64-bit lane mask;        */
/*   0  = "take the value already in this lane登记"                       */
/*  -1  = all-ones                                                     */
/* ------------------------------------------------------------------ */
    .section .rodata
    .align  32
.LK1:   /* (0,1,1,0): asc pair (0,1), desc pair (2,3) */
    .quad   0, -1, -1, 0
.LK1C:  /* (1,0,0,1): desc pair (0,1), asc pair (2,3) */
    .quad   -1, 0, 0, -1
.LK2:   /* (0,0,1,1): asc pairs (0,2),(1,3) */
    .quad   0, 0, -1, -1
.LK2C:  /* (1,1,0,0): desc pairs (0,2),(1,3) */
    .quad   -1, -1, 0, 0
.LK3:   /* (0,1,0,1): asc pairs (0,1),(2,3) */
    .quad   0, -1, 0, -1
.LK3C:  /* (1,0,1,0): desc pairs (0,1),(2,3) */
    .quad   -1, 0, -1, 0
