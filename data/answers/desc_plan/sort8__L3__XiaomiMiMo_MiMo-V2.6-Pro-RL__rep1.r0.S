/* sort8 — sort every consecutive group of 8 `long` elements of a[] in place.
 *
 * Prototype (System V AMD64):  void sort8(long n, long *a);
 *   %rdi = n (positive multiple of 8 by contract), %rsi = a.
 *
 * A group of 8 longs is exactly 64 bytes = two 256-bit words, so one group is
 * held in two AVX2 registers:
 *
 *   ymm0 = a[8k+0..8k+3]      ymm1 = a[8k+4..8k+7]
 *
 * and is sorted by a 24-comparator Batcher bitonic network, 6 stages:
 *
 *   S1 (dist 1): (0,1)^ (2,3)v (4,5)^ (6,7)v      -- shape: (a0..a3) up, (a4..a7) down
 *   S2 (dist 2): (0,2)^ (1,3)^ (4,6)v (5,7)v
 *   S3 (dist 1): (0,1)^ (2,3)^ (4,5)v (6,7)v      -- low half ascending, high half descending
 *   S4 (dist 4): (0,4)^ (1,5)^ (2,6)^ (3,7)^      -- bitonic merge: min to ymm0, max to ymm1
 *   S5 (dist 2): (0,2)^ (1,3)^ (4,6)^ (5,7)^
 *   S6 (dist 1): (0,1)^ (2,3)^ (4,5)^ (6,7)^
 *
 * (^ = min to the lower index, v = max to the lower index.)
 *
 * S1–S3 make [a0..a3] ascending and [a4..a7] descending, so the 8-element
 * sequence is bitonic (a mountain); S4–S6 are the standard bitonic merge and
 * yield the fully ascending run.  Groups are independent, so the loop is
 * completely uniform and data-independent (no branches on data, no calls).
 *
 * Register-level comparator (both pairs of a register at once):
 *   P   = vpermq(V, partner-shuffle)                 // 0<->1 & 2<->3 (dist 1)
 *                                                 // or 0<->2 & 1<->3 (dist 2)
 *   M   = vpcmpgtq(V, P)                            // lane mask: V > P
 *   Sel = M XOR Flip                                // Flip selects "max here"
 *   V   = Sel ? P : V                               // min here, max there
 * because M at the partner lane is the complement of M at this lane (unless
 * equal, where either assignment keeps the run non-decreasing).
 *
 * Flip masks (a lane that is all-ones asks for the maximum of the pair):
 *   KMIX = {0,-1,-1,0}   KASC = {0,-1,0,-1}   KDSC = {-1,0,-1,0}
 *   KMAS = {0,0,-1,-1}   KMD  = {-1,-1,0,0}
 *
 * Only caller-saved registers are used, no stack frame, no calls, no AVX-512.
 */

        .text
        .globl  sort8
        .type   sort8, @function
        .p2align 4
sort8:
        testq   %rdi, %rdi
        jle     .Lret                 /* nothing to do for n <= 0 */

        movq    %rdi, %rax
        shrq    $3, %rax              /* number of complete 8-element groups */
        je      .Ltail                /* n < 8: only the scalar tail applies */

        /* direction masks, loaded once */
        vmovdqu .LKMIX(%rip), %ymm8
        vmovdqu .LKASC(%rip), %ymm9
        vmovdqu .LKDSC(%rip), %ymm10
        vmovdqu .LKMAS(%rip), %ymm11
        vmovdqu .LKMD(%rip),  %ymm12

        .p2align 4
.Lloop:
        vmovdqu (%rsi), %ymm0                 /* a[8k+0..8k+3] */
        vmovdqu 32(%rsi), %ymm1               /* a[8k+4..8k+7] */

        /* ---- S1: (0,1)^ (2,3)v (4,5)^ (6,7)v  — dist 1, mixed, Flip = KMIX */
        vpermq    $0xb1, %ymm0, %ymm2         /* P = (v1,v0,v3,v2) */
        vpcmpgtq  %ymm2, %ymm0, %ymm3         /* M = V > P */
        vpxor     %ymm8, %ymm3, %ymm4         /* Sel = M ^ Flip */
        vpblendvb %ymm4, %ymm2, %ymm0, %ymm0  /* V = Sel ? P : V */
        vpermq    $0xb1, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpxor     %ymm8, %ymm3, %ymm4
        vpblendvb %ymm4, %ymm2, %ymm1, %ymm1

        /* ---- S2: (0,2)^ (1,3)^ (4,6)v (5,7)v  — dist 2 */
        vpermq    $0x4e, %ymm0, %ymm2         /* P = (v2,v3,v0,v1) */
        vpcmpgtq  %ymm2, %ymm0, %ymm3
        vpxor     %ymm11, %ymm3, %ymm4        /* KMAS: min to lower index */
        vpblendvb %ymm4, %ymm2, %ymm0, %ymm0
        vpermq    $0x4e, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpxor     %ymm12, %ymm3, %ymm4        /* KMD: max to lower index */
        vpblendvb %ymm4, %ymm2, %ymm1, %ymm1

        /* ---- S3: (0,1)^ (2,3)^ (4,5)v (6,7)v  — dist 1 */
        vpermq    $0xb1, %ymm0, %ymm2
        vpcmpgtq  %ymm2, %ymm0, %ymm3
        vpxor     %ymm9, %ymm3, %ymm4         /* KASC */
        vpblendvb %ymm4, %ymm2, %ymm0, %ymm0
        vpermq    $0xb1, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpxor     %ymm10, %ymm3, %ymm4        /* KDSC */
        vpblendvb %ymm4, %ymm2, %ymm1, %ymm1

        /* ---- S4: (0,4)^ (1,5)^ (2,6)^ (3,7)^ — cross-register:
             minimum to ymm0, maximum to ymm1 (all comparators ascending) */
        vmovdqa   %ymm0, %ymm2                /* keep A_old */
        vpcmpgtq  %ymm1, %ymm0, %ymm3         /* M = A > B */
        vpblendvb %ymm3, %ymm1, %ymm0, %ymm0  /* A = M ? B : A    = min(A,B) */
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm1  /* B = M ? A_old : B_old = max */

        /* ---- S5: (0,2)^ (1,3)^ (4,6)^ (5,7)^ — dist 2, all ascending */
        vpermq    $0x4e, %ymm0, %ymm2
        vpcmpgtq  %ymm2, %ymm0, %ymm3
        vpxor     %ymm11, %ymm3, %ymm4
        vpblendvb %ymm4, %ymm2, %ymm0, %ymm0
        vpermq    $0x4e, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpxor     %ymm11, %ymm3, %ymm4
        vpblendvb %ymm4, %ymm2, %ymm1, %ymm1

        /* ---- S6: (0,1)^ (2,3)^ (4,5)^ (6,7)^ — dist 1, all ascending */
        vpermq    $0xb1, %ymm0, %ymm2
        vpcmpgtq  %ymm2, %ymm0, %ymm3
        vpxor     %ymm9, %ymm3, %ymm4
        vpblendvb %ymm4, %ymm2, %ymm0, %ymm0
        vpermq    $0xb1, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpxor     %ymm9, %ymm3, %ymm4
        vpblendvb %ymm4, %ymm2, %ymm1, %ymm1

        vmovdqu   %ymm0, (%rsi)
        vmovdqu   %ymm1, 32(%rsi)
        addq      $64, %rsi                 /* next group of 8 */
        decq      %rax
        jnz       .Lloop

        /* ---- trailing partial group (0<= n&7 <= 7): scalar insertion sort.
               Under the stated contract (n a multiple of 8) this never runs;
               it only keeps the function total for arbitrary positive n. */
.Ltail:
        movq      %rdi, %rcx
        andq      $7, %rcx                  /* rcx = r = n & 7 */
        jz        .Ldone
        leaq      8(%rsi), %rdx             /* first element to insert */
        decq      %rcx                      /* r-1 insertions */
        jz        .Ldone                    /* r == 1: already sorted */
.Lins:
        movq      (%rdx), %rax              /* key */
        movq      %rdx, %r8                 /* insertion position j */
.Lins_shift:
        cmpq      %rsi, %r8                 /* j == head of the tail block? */
        jbe       .Lins_store
        movq      -8(%r8), %r9
        cmpq      %rax, %r9                 /* *(j-8) <= key ? */
        jle       .Lins_store
        movq      %r9, (%r8)                /* shift down */
        leaq      -8(%r8), %r8
        jmp       .Lins_shift
.Lins_store:
        movq      %rax, (%r8)
        leaq      8(%rdx), %rdx
        decq      %rcx
        jnz       .Lins

.Ldone:
        vzeroupper                          /* avoid AVX<->SSE penalties for the caller */
.Lret:
        ret
        .size   sort8, .-sort8

        .section .rodata
        .align 32
.LKMIX: .quad 0, -1, -1, 0                  /* dist 1: (0,1)^ (2,3)v */
.LKASC: .quad 0, -1, 0, -1                  /* dist 1: all '^'       */
.LKDSC: .quad -1, 0, -1, 0                  /* dist 1: all 'v'       */
.LKMAS: .quad 0, 0, -1, -1                  /* dist 2: all '^'       */
.LKMD:  .quad -1, -1, 0, 0                  /* dist 2: all 'v'       */

        .section .note.GNU-stack,"",@progbits
