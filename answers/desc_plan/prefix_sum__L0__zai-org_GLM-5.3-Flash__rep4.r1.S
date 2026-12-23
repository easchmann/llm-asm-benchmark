/* prefix_sum(long n, const long *a, long *out)               */
/* System V AMD64: n = rdi, a = rsi, out = rdx                */
/* Computes out[i] = a[0] + ... + a[i] for i in [0, n).       */
/* AVX2 main loop: 4 elements per iteration (in-block        */
/* 2-step scan), scalar carry across blocks; scalar loop     */
/* for the n mod 4 tail.                                     */

    .text
    .globl prefix_sum
prefix_sum:
    /* rcx = element counter i (0 elements processed) */
    xor     ecx, ecx
    /* r8 = scalar running carry s = 0 */
    xor     r8d, r8d
    /* ymm4 = zero vector (used with vpblendd) */
    vpxor   xmm4, xmm4, xmm4
    /* if n < 4, skip the vector loop entirely (covers n = 1..3) */
    cmp     rdi, 4
    jb      .Lscalar_tail

.Lvec_loop:
    /* ymm3 = [d0, d1, d2, d3] = a[i..i+3] */
    vmovdqu ymm3, [rsi]

    /* step 1 of the in-block scan */
    /* ymm1 = [d0, d0, d2, d2] */
    vpermq  ymm1, ymm3, 0xA0
    /* ymm1 = [0, d0, 0, d2]  (zero qwords 0 and 2; keep 32-bit lanes 2,3,6,7) */
    vpblendd ymm1, ymm4, ymm1, 0xCC
    /* ymm0 = t = [d0, d0+d1, d2, d2+d3] */
    vpaddq  ymm0, ymm3, ymm1

    /* step 2 of the in-block scan */
    /* ymm2 = all qwords = t1 */
    vpermq  ymm2, ymm0, 0x55
    /* ymm2 = [0, 0, t1, t1]  (zero qwords 0 and 1) */
    vpblendd ymm2, ymm2, ymm4, 0x0F
    /* ymm0 = [d0, d0+d1, d0+d1+d2, d0+d1+d2+d3]  (inclusive scan of block) */
    vpaddq  ymm0, ymm0, ymm2

    /* add the running carry s to every lane */
    vmovq   xmm5, r8
    vbroadcastq ymm5, xmm5
    vpaddq  ymm0, ymm0, ymm5

    /* store the 4 prefix sums (unaligned; no alignment assumption) */
    vmovdqu [rdx], ymm0

    /* update carry: s = lane 3 of ymm0 = s + d0+d1+d2+d3 */
    vextracti128 xmm6, ymm0, 1
    vpextrq r8, xmm6, 1

    /* advance pointers and counter */
    add     rsi, 32
    add     rdx, 32
    add     rcx, 4
    cmp     rcx, rdi
    jb      .Lvec_loop

.Lscalar_tail:
    /* handle the last (n mod 4) elements (or all of them when n < 4) */
    cmp     rcx, rdi
    jae     .Ldone
    mov     rax, [rsi]
    add     r8, rax
    mov     [rdx], r8
    add     rsi, 8
    add     rdx, 8
    add     rcx, 1
    jmp     .Lscalar_tail

.Ldone:
    vzeroupper
    ret
