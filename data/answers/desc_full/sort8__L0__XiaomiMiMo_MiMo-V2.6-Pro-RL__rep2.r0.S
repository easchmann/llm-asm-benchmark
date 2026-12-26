/*
 * sort8(long n, long *a)
 *
 * x86-64, System V ABI, GNU assembler (AT&T).
 *
 * a[] is sorted in place; n is a positive multiple of 8, so the array is a
 * sequence of n/8 disjoint groups of 8 longs.  Each group is sorted with the
 * 19-comparator Batcher odd-even sorting network (NET[19][2]).
 *
 * Implementation:
 *   Hot path:  4 groups (32 elements) are handled together.  The 32 loaded
 *   qwords are transposed so that the four groups occupy the four 64-bit
 *   lanes of the ymm registers:
 *
 *       Rk = [ g0[k], g1[k], g2[k], g3[k] ]     (k = position 0..7)
 *
 *   The whole network is then executed lane-wise with AVX2 compare/blend
 *   (4 groups per instruction).  Afterwards the data is transposed back to
 *   memory layout and stored.
 *
 *   Tail:      at most three groups (0, 8, 16 or 24 elements) remain and are
 *   sorted by a scalar version of the same network.
 *
 * Register map while the network runs on a batch:
 *   ymm12 = R0   ymm13 = R1   ymm14 = R2   ymm15 = R3
 *   ymm0  = R4   ymm2  = R5   ymm4  = R6   ymm6  = R7
 *   ymm8 = scratch (copy of R_i)  ymm9 = lane mask
 */

        .text
        .globl  sort8
        .type   sort8, @function

/* -------------------------------------------------------------------------
 * Scalar compare-exchange of the two elements with byte offsets ia < ib of
 * the 8-element group starting at %rsi:
 *        a[ia] = min(old a[ia], old a[ib])
 *        a[ib] = max(old a[ia], old a[ib])
 * ------------------------------------------------------------------------- */
        .macro  CMINMAX ia, ib
        mov     \ia(%rsi), %rax          /* rax = v[i] */
        mov     \ib(%rsi), %rdx          /* rdx = v[j] */
        mov     %rax, %rcx               /* keep v[i] */
        cmp     %rdx, %rax               /* v[i] ? v[j] (signed) */
        cmovg   %rdx, %rax               /* rax = min */
        cmovg   %rcx, %rdx               /* rdx = max */
        mov     %rax, \ia(%rsi)
        mov     %rdx, \ib(%rsi)
        .endm

/* -------------------------------------------------------------------------
 * AVX2 lane-wise compare-exchange:  A := min(A,B), B := max(A,B).
 * ymm8 = scratch copy of A, ymm9 = lane mask (neither is a value register).
 * ------------------------------------------------------------------------- */
        .macro  VMINMAX A, B
        vmovdqa   \A, %ymm8              /* ymm8 = old A */
        vpcmpgtq  \B, \A, %ymm9          /* ymm9 = (A > B) per 64-bit lane */
        vpblendvb %ymm9, \B, \A, \A      /* A = (A > B) ? B : A = min */
        vpblendvb %ymm9, %ymm8, \B, \B   /* B = (A > B) ? A : B = max */
        .endm

/* ========================================================================= */

sort8:
        mov     %rdi, %rcx
        shr     $5, %rcx                 /* number of 32-element batches */
        jz      .Ltail

/* -------------------------------------------------------------------------
 * Batch loop: 32 elements (4 groups) per iteration, %rsi points at batch.
 * ------------------------------------------------------------------------- */
.Lbatch:
        /* ---- load: L0..L7 = ymm0..ymm7 ---- */
        vmovdqu 0x00(%rsi), %ymm0       /* g0 [p0 p1 p2 p3] */
        vmovdqu 0x20(%rsi), %ymm1       /* g0 [p4 p5 p6 p7] */
        vmovdqu 0x40(%rsi), %ymm2       /* g1 [p0 p1 p2 p3] */
        vmovdqu 0x60(%rsi), %ymm3       /* g1 [p4 p5 p6 p7] */
        vmovdqu 0x80(%rsi), %ymm4       /* g2 [p0 p1 p2 p3] */
        vmovdqu 0xa0(%rsi), %ymm5       /* g2 [p4 p5 p6 p7] */
        vmovdqu 0xc0(%rsi), %ymm6       /* g3 [p0 p1 p2 p3] */
        vmovdqu 0xe0(%rsi), %ymm7       /* g3 [p4 p5 p6 p7] */

        /* ---- transpose to position-major layout ----
         * S_A = [g0p0 g1p0 g0p2 g1p2]   S_B = [g0p1 g1p1 g0p3 g1p3]
         * S_C = [g2p0 g3p0 g2p2 g3p2]   S_D = [g2p1 g3p1 g2p3 g3p3]  */
        vpunpcklqdq %ymm2, %ymm0, %ymm8
        vpunpckhqdq %ymm2, %ymm0, %ymm9
        vpunpcklqdq %ymm6, %ymm4, %ymm10
        vpunpckhqdq %ymm6, %ymm4, %ymm11
        vperm2i128  $0x20, %ymm10, %ymm8, %ymm12   /* R0 = [g0p0 g1p0 g2p0 g3p0] */
        vperm2i128  $0x20, %ymm11, %ymm9, %ymm13   /* R1 = [g0p1 g1p1 g2p1 g3p1] */
        vperm2i128  $0x31, %ymm10, %ymm8, %ymm14   /* R2 = [g0p2 g1p2 g2p2 g3p2] */
        vperm2i128  $0x31, %ymm11, %ymm9, %ymm15   /* R3 = [g0p3 g1p3 g2p3 g3p3] */

        vpunpcklqdq %ymm3, %ymm1, %ymm8
        vpunpckhqdq %ymm3, %ymm1, %ymm9
        vpunpcklqdq %ymm7, %ymm5, %ymm10
        vpunpckhqdq %ymm7, %ymm5, %ymm11
        vperm2i128  $0x20, %ymm10, %ymm8, %ymm0    /* R4 = [g0p4 g1p4 g2p4 g3p4] */
        vperm2i128  $0x20, %ymm11, %ymm9, %ymm2    /* R5 = [g0p5 g1p5 g2p5 g3p5] */
        vperm2i128  $0x31, %ymm10, %ymm8, %ymm4    /* R6 = [g0p6 g1p6 g2p6 g3p6] */
        vperm2i128  $0x31, %ymm11, %ymm9, %ymm6    /* R7 = [g0p7 g1p7 g2p7 g3p7] */

        /* ---- 19 compare-exchanges of the sorting network ----
         * (min goes to the first index, max to the second)                */
        VMINMAX %ymm12, %ymm13          /* (0,1) */
        VMINMAX %ymm14, %ymm15          /* (2,3) */
        VMINMAX %ymm0,  %ymm2           /* (4,5) */
        VMINMAX %ymm4,  %ymm6           /* (6,7) */
        VMINMAX %ymm12, %ymm14          /* (0,2) */
        VMINMAX %ymm13, %ymm15          /* (1,3) */
        VMINMAX %ymm0,  %ymm4           /* (4,6) */
        VMINMAX %ymm2,  %ymm6           /* (5,7) */
        VMINMAX %ymm13, %ymm14          /* (1,2) */
        VMINMAX %ymm2,  %ymm4           /* (5,6) */
        VMINMAX %ymm12, %ymm0           /* (0,4) */
        VMINMAX %ymm15, %ymm6           /* (3,7) */
        VMINMAX %ymm13, %ymm2           /* (1,5) */
        VMINMAX %ymm14, %ymm4           /* (2,6) */
        VMINMAX %ymm13, %ymm0           /* (1,4) */
        VMINMAX %ymm15, %ymm4           /* (3,6) */
        VMINMAX %ymm14, %ymm0           /* (2,4) */
        VMINMAX %ymm15, %ymm2           /* (3,5) */
        VMINMAX %ymm15, %ymm0           /* (3,4) */

        /* ---- transpose back and store (positions 0..3) ---- */
        vperm2i128  $0x20, %ymm14, %ymm12, %ymm8   /* [g0p0 g1p0 g0p2 g1p2] */
        vperm2i128  $0x31, %ymm14, %ymm12, %ymm10  /* [g2p0 g3p0 g2p2 g3p2] */
        vperm2i128  $0x20, %ymm15, %ymm13, %ymm9   /* [g0p1 g1p1 g0p3 g1p3] */
        vperm2i128  $0x31, %ymm15, %ymm13, %ymm11  /* [g2p1 g3p1 g2p3 g3p3] */
        vpunpcklqdq %ymm9, %ymm8,  %ymm12          /* g0 [p0 p1 p2 p3] */
        vpunpckhqdq %ymm9, %ymm8,  %ymm13          /* g1 [p0 p1 p2 p3] */
        vpunpcklqdq %ymm11, %ymm10, %ymm14         /* g2 [p0 p1 p2 p3] */
        vpunpckhqdq %ymm11, %ymm10, %ymm15         /* g3 [p0 p1 p2 p3] */
        vmovdqu %ymm12, 0x00(%rsi)
        vmovdqu %ymm13, 0x40(%rsi)
        vmovdqu %ymm14, 0x80(%rsi)
        vmovdqu %ymm15, 0xc0(%rsi)

        /* ---- transpose back and store (positions 4..7) ---- */
        vperm2i128  $0x20, %ymm4, %ymm0, %ymm8     /* [g0p4 g1p4 g0p6 g1p6] */
        vperm2i128  $0x31, %ymm4, %ymm0, %ymm10    /* [g2p4 g3p4 g2p6 g3p6] */
        vperm2i128  $0x20, %ymm6, %ymm2, %ymm9     /* [g0p5 g1p5 g0p7 g1p7] */
        vperm2i128  $0x31, %ymm6, %ymm2, %ymm11    /* [g2p5 g3p5 g2p7 g3p7] */
        vpunpcklqdq %ymm9, %ymm8,  %ymm0           /* g0 [p4 p5 p6 p7] */
        vpunpckhqdq %ymm9, %ymm8,  %ymm2           /* g1 [p4 p5 p6 p7] */
        vpunpcklqdq %ymm11, %ymm10, %ymm4          /* g2 [p4 p5 p6 p7] */
        vpunpckhqdq %ymm11, %ymm10, %ymm6          /* g3 [p4 p5 p6 p7] */
        vmovdqu %ymm0, 0x20(%rsi)
        vmovdqu %ymm2, 0x60(%rsi)
        vmovdqu %ymm4, 0xa0(%rsi)
        vmovdqu %ymm6, 0xe0(%rsi)

        add     $256, %rsi
        dec     %rcx
        jnz     .Lbatch

/* -------------------------------------------------------------------------
 * Tail: 0, 8, 16 or 24 elements are left; sort each remaining group of 8
 * with the same 19 comparators (kernel offsets:  i -> 8*i).
 * ------------------------------------------------------------------------- */
.Ltail:
        and     $31, %rdi               /* remaining elements */
        jz      .Ldone

.Lone:
        CMINMAX 0x00, 0x08              /* (0,1) */
        CMINMAX 0x10, 0x18              /* (2,3) */
        CMINMAX 0x20, 0x28              /* (4,5) */
        CMINMAX 0x30, 0x38              /* (6,7) */
        CMINMAX 0x00, 0x10              /* (0,2) */
        CMINMAX 0x08, 0x18              /* (1,3) */
        CMINMAX 0x20, 0x30              /* (4,6) */
        CMINMAX 0x28, 0x38              /* (5,7) */
        CMINMAX 0x08, 0x10              /* (1,2) */
        CMINMAX 0x28, 0x30              /* (5,6) */
        CMINMAX 0x00, 0x20              /* (0,4) */
        CMINMAX 0x18, 0x38              /* (3,7) */
        CMINMAX 0x08, 0x28              /* (1,5) */
        CMINMAX 0x10, 0x30              /* (2,6) */
        CMINMAX 0x08, 0x20              /* (1,4) */
        CMINMAX 0x18, 0x30              /* (3,6) */
        CMINMAX 0x10, 0x20              /* (2,4) */
        CMINMAX 0x18, 0x28              /* (3,5) */
        CMINMAX 0x18, 0x20              /* (3,4) */

        add     $64, %rsi
        sub     $8, %rdi
        jnz     .Lone

.Ldone:
        ret

        .size   sort8, .-sort8

        .section .note.GNU-stack,"",@progbits
