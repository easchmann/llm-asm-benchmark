/* sort8: sort each consecutive group of 8 longs in place, ascending.
 *
 * void sort8(long n, long *a)
 *   rdi = n (positive multiple of 8), rsi = a
 *
 * Batcher odd-even merge sort network for 8 elements, 6 layers / 19 comparators:
 *   L1: (0,1)(2,3)(4,5)(6,7)
 *   L2: (0,2)(1,3)(4,6)(5,7)
 *   L3: (1,2)(5,6)
 *   L4: (0,4)(1,5)(2,6)(3,7)
 *   L5: (2,4)(3,5)
 *   L6: (1,2)(3,4)(5,6)
 *
 * Each layer is evaluated as a lane-wise compare-exchange between two ymm
 * registers:  lo_i = min(x_i,y_i), hi_i = max(x_i,y_i).  AVX2 has no 64-bit
 * integer min/max, so we use vpcmpgtq to build a mask and vblendvpd twice.
 * Layers with fewer than 4 comparators are padded with self-vs-self pairs,
 * which are no-ops since min(v,v)=max(v,v)=v.
 *
 * Requires AVX2 (vpcmpgtq on ymm, vpermq).  No AVX-512, no calls.
 */

    .text
    .globl  sort8
    .type   sort8, @function

/* cmpxchg: given x=%ymm0, y=%ymm1 compute
 *   %ymm0 = min(x,y) lanewise, %ymm1 = max(x,y) lanewise
 * using %ymm2 as scratch for the signed-greater-than mask.
 * vpcmpgtq Y, X -> mask lanes where X > Y  (operands: src2, src1, dst with
 * AT&T reversal: vpcmpgtq %ymm1,%ymm0,%ymm2 sets mask where ymm0 > ymm1).
 * vblendvpd mask,src2,src1,dst : dst_i = (mask_i signbit) ? src2_i : src1_i.
 */
.macro CMPXCHG
    vpcmpgtq    %ymm1, %ymm0, %ymm2      /* mask = (x > y) */
    vblendvpd   %ymm2, %ymm1, %ymm0, %ymm3   /* min = mask ? y : x */
    vblendvpd   %ymm2, %ymm0, %ymm1, %ymm1   /* max = mask ? x : y */
    vmovapd     %ymm3, %ymm0
.endm

sort8:
    /* n is a positive multiple of 8, so there is at least one group. */
    shrq    $3, %rdi                     /* rdi = number of groups = n/8 */
    jz      .Ldone                       /* defensive: nothing to do */

    .p2align 4
.Lgroup:
    /* ---- load: x = a[0..3], y = a[4..7] ---- */
    vmovupd (%rsi), %ymm0                /* x = [v0 v1 v2 v3] */
    vmovupd 32(%rsi), %ymm1              /* y = [v4 v5 v6 v7] */

    /* ---- arrange for L1: want x={v0,v2,v4,v6}, y={v1,v3,v5,v7} ---- */
    /* 0xD8 = (3,1,2,0) -> [q0 q2 q1 q3] */
    vpermq      $0xD8, %ymm0, %ymm0      /* [v0 v2 v1 v3] */
    vpermq      $0xD8, %ymm1, %ymm1      /* [v4 v6 v5 v7] */
    /* gather low halves into x, high halves into y */
    vperm2i128  $0x20, %ymm1, %ymm0, %ymm4   /* [v0 v2 v4 v6] */
    vperm2i128  $0x31, %ymm1, %ymm0, %ymm1   /* [v1 v3 v5 v7] */
    vmovapd     %ymm4, %ymm0

    /* ---- L1: (0,1)(2,3)(4,5)(6,7) ---- */
    CMPXCHG
    /* x = [p0 p2 p4 p6], y = [p1 p3 p5 p7]  (p = partially sorted values) */

    /* ---- arrange for L2: pairs (0,2)(1,3)(4,6)(5,7) ----
     * need x' = [p0 p1 p4 p5], y' = [p2 p3 p6 p7]
     * i.e. interleave x and y within each 128-bit lane.
     */
    vunpcklpd   %ymm1, %ymm0, %ymm4      /* [p0 p1 p4 p5] */
    vunpckhpd   %ymm1, %ymm0, %ymm1      /* [p2 p3 p6 p7] */
    vmovapd     %ymm4, %ymm0

    /* ---- L2 ---- */
    CMPXCHG
    /* x = [q0 q1 q4 q5], y = [q2 q3 q6 q7] */

    /* ---- arrange for L3: pairs (1,2)(5,6), pad (0,0)(4,4) ----
     * x' = [q0 q1 q4 q5]  (slot0 = q0 pad, slot1 = q1)
     * y' = [q0 q2 q4 q6]
     * Element q1 is x[1]; q2 is y[0]; q5 is x[3]; q6 is y[2].
     * Build x' = [q0 q1 q4 q5] = current x (already correct).
     * Build y' = [q0 q2 q4 q6]: take q0 from x[0], q2 from y[0],
     *                           q4 from x[2], q6 from y[2].
     */
    vunpcklpd   %ymm1, %ymm0, %ymm4      /* [q0 q2 q4 q6] */
    /* keep x as-is; y' = ymm4, but we must preserve q3 and q7 for later */
    vunpckhpd   %ymm1, %ymm0, %ymm5      /* [q1 q3 q5 q7]  (saves q3,q7) */
    vmovapd     %ymm4, %ymm1             /* y = [q0 q2 q4 q6] */
    /* x must be [q0 q1 q4 q5]: that is unpcklpd of (x,y5) pattern... build it */
    vunpcklpd   %ymm5, %ymm0, %ymm0      /* [q0 q1 q4 q5] */

    /* ---- L3: lanes 1 and 3 do real work; lanes 0,2 compare q0/q4 with
     *      themselves (no-op).  ---- */
    CMPXCHG
    /* lane0: q0 (both), lane1: min/max of (q1,q2) -> r1,r2
     * lane2: q4 (both),  lane3: min/max of (q5,q6) -> r5,r6
     * x = [q0 r1 q4 r5], y = [q0 r2 q4 r6]
     * q3 = ymm5[1], q7 = ymm5[3] still held in %ymm5.
     */

    /* ---- Collect the 8 values in slot order 0..7 into two registers:
     * lower half L = [r0 r1 r2 r3], upper half H = [r4 r5 r6 r7]
     * with r0=q0, r3=q3, r4=q4, r7=q7.
     *   r0 = x[0], r1 = x[1], r2 = y[1], r3 = ymm5[1]
     *   r4 = x[2], r5 = x[3], r6 = y[3], r7 = ymm5[3]
     */
    /* t = [r2 r3 r6 r7] : r2 from y[1], r3 from ymm5[1], r6 y[3], r7 ymm5[3] */
    vunpckhpd   %ymm5, %ymm1, %ymm6      /* [y1 s1 y3 s3] = [r2 r3 r6 r7] */
    /* x already = [r0 r1 r4 r5] */
    /* L = [r0 r1 r2 r3] = low128(x) : low128(t) */
    vperm2i128  $0x20, %ymm6, %ymm0, %ymm1   /* [r0 r1 r2 r3] */
    /* H = [r4 r5 r6 r7] = high128(x) : high128(t) */
    vperm2i128  $0x31, %ymm6, %ymm0, %ymm7   /* [r4 r5 r6 r7] */
    vmovapd     %ymm1, %ymm0             /* x = L */
    vmovapd     %ymm7, %ymm1             /* y = H */

    /* ---- L4: (0,4)(1,5)(2,6)(3,7) : exactly lanewise on (L,H) ---- */
    CMPXCHG
    /* x = [s0 s1 s2 s3], y = [s4 s5 s6 s7] */

    /* ---- arrange for L5: (2,4)(3,5), pad with self pairs ----
     * x' lanes: [s0 s1 s2 s3]  -> want low side  = (s2,s3) in lanes 2,3
     * Use: x' = [s0 s1 s2 s3] (unchanged), y' = [s0 s1 s4 s5]
     *   lanes 0,1 compare s0,s1 with themselves (no-op)
     *   lane2: (s2,s4), lane3: (s3,s5)
     * s6,s7 must be preserved: they live in y[2],y[3].
     */
    vperm2i128  $0x20, %ymm1, %ymm0, %ymm4   /* [s0 s1 s4 s5] */
    /* save s6,s7 : high128 of y */
    vextractf128 $1, %ymm1, %xmm5            /* [s6 s7] */
    vmovapd     %ymm4, %ymm1                 /* y = [s0 s1 s4 s5] */

    /* ---- L5 ---- */
    CMPXCHG
    /* lane0: s0, lane1: s1, lane2: (t2,t4), lane3: (t3,t5)
     * x = [s0 s1 t2 t3], y = [s0 s1 t4 t5]; s6,s7 in xmm5.
     */

    /* ---- Collect slot order: L = [t0 t1 t2 t3] = x  (t0=s0,t1=s1)
     *                          H = [t4 t5 t6 t7] = high128(y) : xmm5
     */
    vperm2i128  $0x31, %ymm5, %ymm1, %ymm1   /* [t4 t5 s6 s7] = [t4 t5 t6 t7] */
    /* x already = [t0 t1 t2 t3] */

    /* ---- arrange for L6: (1,2)(3,4)(5,6), pad (0,0) ----
     * Want lanewise pairs:
     *   lane0: (t0,t0) no-op
     *   lane1: (t1,t2)
     *   lane2: (t3,t4)
     *   lane3: (t5,t6)
     * x' = [t0 t1 t3 t5], y' = [t0 t2 t4 t6]; t7 preserved separately.
     * Currently x = [t0 t1 t2 t3], y = [t4 t5 t6 t7].
     */
    /* save t7 */
    vpermq      $0xFF, %ymm1, %ymm6      /* broadcast t7 */
    /* x' = [t0 t1 t3 t5]: t0,t1,t3 from x (lanes 0,1,3), t5 from y lane1 */
    vpermq      $0xD8, %ymm0, %ymm4      /* [t0 t2 t1 t3] */
    vpermq      $0xD8, %ymm1, %ymm5      /* [t4 t6 t5 t7] */
    /* ymm4 = [t0 t2 | t1 t3], ymm5 = [t4 t6 | t5 t7] */
    /* x' = [t0 t1 t3 t5] : need t0 (ymm4[0]), t1 (ymm4[2]), t3 (ymm4[3]), t5 (ymm5[2]) */
    /* y' = [t0 t2 t4 t6] : t0 (ymm4[0]), t2 (ymm4[1]), t4 (ymm5[0]), t6 (ymm5[1]) */
    vperm2i128  $0x20, %ymm5, %ymm4, %ymm1   /* [t0 t2 t4 t6] = y' */
    vperm2i128  $0x31, %ymm5, %ymm4, %ymm7   /* [t1 t3 t5 t7] */
    /* x' = [t0 t1 t3 t5] = blend: lane0 from ymm1(t0), lanes1..3 from
     * ymm7 shifted left by one: need [t0, t1, t3, t5].
     * ymm7 = [t1 t3 t5 t7]; rotate right by one lane -> [t7 t1 t3 t5],
     * then overwrite lane0 with t0.
     */
    vpermq      $0x90, %ymm7, %ymm0      /* 0x90=(2,1,0,0) -> [t1 t1 t3 t5] */
    vblendpd    $0x01, %ymm1, %ymm0, %ymm0   /* lane0 <- t0 : [t0 t1 t3 t5] */

    /* ---- L6 ---- */
    CMPXCHG
    /* lane0: t0 (no-op), lane1: (u1,u2), lane2: (u3,u4), lane3: (u5,u6)
     * x = [u0 u1 u3 u5], y = [u0 u2 u4 u6], u7 broadcast in ymm6.
     * Final sorted order: u0 u1 u2 u3 u4 u5 u6 u7.
     */

    /* ---- store: build [u0 u1 u2 u3] and [u4 u5 u6 u7] ---- */
    /* interleave x,y within 128-bit lanes:
     * unpcklpd(x,y) = [x0 y0 | x2 y2] = [u0 u0 u3 u4]
     * unpckhpd(x,y) = [x1 y1 | x3 y3] = [u1 u2 u5 u6]
     */
    vunpcklpd   %ymm1, %ymm0, %ymm4      /* [u0 u0 u3 u4] */
    vunpckhpd   %ymm1, %ymm0, %ymm5      /* [u1 u2 u5 u6] */
    /* low  = [u0 u1 u2 u3] : u0 from ymm4[0], u1,u2 from ymm5[0..1], u3 ymm4[2] */
    vperm2i128  $0x20, %ymm5, %ymm4, %ymm2   /* [u0 u0 u1 u2] */
    vperm2i128  $0x31, %ymm5, %ymm4, %ymm3   /* [u3 u4 u5 u6] */
    /* ymm2 = [u0 u0 u1 u2], ymm3 = [u3 u4 u5 u6] */
    /* low = [u0 u1 u2 u3]: lanes0..2 = ymm2 lanes 0,2,3 ; lane3 = ymm3 lane0 */
    vpermq      $0xE9, %ymm2, %ymm7      /* 0xE9=(3,2,2,1) -> [u0 u1 u2 u2] */
    vpermq      $0x00, %ymm3, %ymm2      /* broadcast u3 */
    vblendpd    $0x08, %ymm2, %ymm7, %ymm7   /* lane3 <- u3 : [u0 u1 u2 u3] */
    vmovupd     %ymm7, (%rsi)

    /* high = [u4 u5 u6 u7]: ymm3 = [u3 u4 u5 u6] rotate left one, lane3 = u7 */
    vpermq      $0xF9, %ymm3, %ymm3      /* 0xF9=(3,3,2,1) -> [u4 u5 u6 u6] */
    vblendpd    $0x08, %ymm6, %ymm3, %ymm3   /* lane3 <- u7 */
    vmovupd     %ymm3, 32(%rsi)

    addq    $64, %rsi
    decq    %rdi
    jnz     .Lgroup

.Ldone:
    vzeroupper
    ret
    .size   sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
