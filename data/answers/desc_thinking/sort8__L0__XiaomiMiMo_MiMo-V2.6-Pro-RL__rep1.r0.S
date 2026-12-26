/*
 * sort8 - sort groups of 8 signed 64-bit words (in place, ascending).
 *
 *   void sort8(long n, long *a);            (rdi = n, rsi = a)
 *
 * The 19-comparator network is executed on each group of 8 words;
 * every comparator (i,j) with i<j is
 *      v[i] = min(v[i],v[j]),  v[j] = max(v[i],v[j]).
 *
 * Data layout during the work on one group:
 *      ymm0 = v[0..3], ymm1 = v[4..7]
 *
 * Each network layer is done with
 *      vpermq     -> build the partner / align the two operands
 *      vpcmpgtq   -> mask
 *      2 x vpblendvb -> lo = min, hi = max  (both replicated)
 *      vpblendd   -> put lo / hi back at the positions required by the net
 *
 * x86-64 System V Unix, GNU assembler, AT&T syntax, SSE2/AVX/AVX2 only.
 */

        .text
        .globl  sort8
        .type   sort8, @function
        .p2align 4
sort8:
        testq   %rdi, %rdi
        jle     .Ldone
        leaq    (%rsi,%rdi,8), %rax          /* one past the last element */

        .p2align 4
.Lloop:
        vmovdqu (%rsi), %ymm0                /* ymm0 = v[0..3] */
        vmovdqu 32(%rsi), %ymm1              /* ymm1 = v[4..7] */

        /* ---- sort v[0..3] : (0,1) (2,3) ---- */
        vpermq   $0xB1, %ymm0, %ymm2         /* w = [v1,v0,v3,v2] */
        vpcmpgtq %ymm2, %ymm0, %ymm4         /* m = (x > w)       */
        vpblendvb %ymm4, %ymm2, %ymm0, %ymm5 /* lo */
        vpblendvb %ymm4, %ymm0, %ymm2, %ymm6 /* hi */
        vpblendd $0xCC, %ymm6, %ymm5, %ymm0  /* v0=lo01 v1=hi01 v2=lo23 v3=hi23 */

        /* ---- sort v[0..3] : (0,2) (1,3) ---- */
        vpermq   $0x4E, %ymm0, %ymm2         /* w = [v2,v3,v0,v1] */
        vpcmpgtq %ymm2, %ymm0, %ymm4
        vpblendvb %ymm4, %ymm2, %ymm0, %ymm5
        vpblendvb %ymm4, %ymm0, %ymm2, %ymm6
        vpblendd $0xF0, %ymm6, %ymm5, %ymm0  /* v0=lo02 v1=lo13 v2=hi02 v3=hi13 */

        /* ---- sort v[0..3] : (1,2) ---- */
        vpermq   $0xD8, %ymm0, %ymm2         /* w = [v0,v2,v1,v3] */
        vpcmpgtq %ymm2, %ymm0, %ymm4
        vpblendvb %ymm4, %ymm2, %ymm0, %ymm5
        vpblendvb %ymm4, %ymm0, %ymm2, %ymm6
        vpblendd $0x30, %ymm6, %ymm5, %ymm0  /* v1=lo12 v2=hi12 (v0,v3 untouched) */

        /* ---- sort v[4..7] : (4,5) (6,7) ---- */
        vpermq   $0xB1, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm4
        vpblendvb %ymm4, %ymm2, %ymm1, %ymm5
        vpblendvb %ymm4, %ymm1, %ymm2, %ymm6
        vpblendd $0xCC, %ymm6, %ymm5, %ymm1

        /* ---- sort v[4..7] : (4,6) (5,7) ---- */
        vpermq   $0x4E, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm4
        vpblendvb %ymm4, %ymm2, %ymm1, %ymm5
        vpblendvb %ymm4, %ymm1, %ymm2, %ymm6
        vpblendd $0xF0, %ymm6, %ymm5, %ymm1

        /* ---- sort v[4..7] : (5,6) ---- */
        vpermq   $0xD8, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm4
        vpblendvb %ymm4, %ymm2, %ymm1, %ymm5
        vpblendvb %ymm4, %ymm1, %ymm2, %ymm6
        vpblendd $0x30, %ymm6, %ymm5, %ymm1

        /*
         * ---- merge ----
         * (0,4) (3,7) (1,5) (2,6): every one of them is (v[k], v[k+4]),
         * with min going to v[k] (ymm0) and max to v[k+4] (ymm1),
         * so the whole layer is one aligned min/max of the two vectors.
         */
        vpcmpgtq  %ymm1, %ymm0, %ymm4        /* m = (A > B) */
        vpblendvb %ymm4, %ymm1, %ymm0, %ymm5 /* lo = min(A,B) */
        vpblendvb %ymm4, %ymm0, %ymm1, %ymm6 /* hi = max(A,B) */
        vmovdqa   %ymm5, %ymm0
        vmovdqa   %ymm6, %ymm1

        /* (1,4) (3,6):  v[1]<->v[4], v[3]<->v[6] */
        vpermq   $0xF5, %ymm0, %ymm2         /* [v1,v1,v3,v3] aligned to v[4],v[6] */
        vpcmpgtq %ymm1, %ymm2, %ymm4         /* valid in slots 0 and 2 */
        vpblendvb %ymm4, %ymm1, %ymm2, %ymm5 /* lo0=min(v1,v4), lo2=min(v3,v6) */
        vpblendvb %ymm4, %ymm2, %ymm1, %ymm6 /* hi0=...,          hi2=...       */
        vpermq   $0xA0, %ymm5, %ymm2         /* [lo0,lo0,lo2,lo2] */
        vpblendd $0xCC, %ymm2, %ymm0, %ymm0  /* v1=lo0, v3=lo2 */
        vpblendd $0x33, %ymm6, %ymm1, %ymm1  /* v4=hi0, v6=hi2 */

        /* (2,4) (3,5):  v[2]<->v[4], v[3]<->v[5] */
        vpermq   $0x0E, %ymm0, %ymm2         /* [v2,v3,...] */
        vpcmpgtq %ymm1, %ymm2, %ymm4         /* valid in slots 0 and 1 */
        vpblendvb %ymm4, %ymm1, %ymm2, %ymm5 /* lo0=min(v2,v4), lo1=min(v3,v5) */
        vpblendvb %ymm4, %ymm2, %ymm1, %ymm6 /* hi0=...,        hi1=...        */
        vpermq   $0x40, %ymm5, %ymm2         /* [lo0,lo0,lo0,lo1] */
        vpblendd $0xF0, %ymm2, %ymm0, %ymm0  /* v2=lo0, v3=lo1 */
        vpblendd $0x0F, %ymm6, %ymm1, %ymm1  /* v4=hi0, v5=hi1 */

        /* (3,4):  v[3] <-> v[4] */
        vpermq   $0xFF, %ymm0, %ymm2         /* v3 replicated */
        vpermq   $0x00, %ymm1, %ymm3         /* v4 replicated */
        vpcmpgtq %ymm3, %ymm2, %ymm4
        vpblendvb %ymm4, %ymm3, %ymm2, %ymm5 /* lo */
        vpblendvb %ymm4, %ymm2, %ymm3, %ymm6 /* hi */
        vpblendd $0xC0, %ymm5, %ymm0, %ymm0  /* v3 = lo */
        vpblendd $0x03, %ymm6, %ymm1, %ymm1  /* v4 = hi */

        vmovdqu %ymm0, (%rsi)
        vmovdqu %ymm1, 32(%rsi)
        addq    $64, %rsi
        cmpq    %rax, %rsi
        jb      .Lloop

.Ldone:
        vzeroupper
        ret
        .size   sort8, .-sort8

        .section .note.GNU-stack,"",@progbits
