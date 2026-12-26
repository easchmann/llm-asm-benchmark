/* call-id: 969918 */
/*
 * void prefix_sum(long n, const long *a, long *out)
 *
 *   out[i] = a[0] + a[1] + ... + a[i]      for 0 <= i < n   (n >= 1)
 *
 * System V AMD64 calling convention: n = rdi (long), a = rsi, out = rdx.
 * Uses only SSE2/AVX/AVX2 (no AVX-512). Leaf function: no calls, no stack.
 *
 * Main loop scans 4 longs per iteration with an in-register scan:
 *
 *   y = [e0,e1,e2,e3]
 *   y += [0,e0,e1,e2]                -> [e0, e0+e1, e1+e2,   e2+e3]
 *   y += [0,0,y[0],y[1]]             -> [e0, e0+e1, e0+e1+e2, e0+...+e3]
 *
 *   (the first shift is built from vpermq + vpblendd against a zero register,
 *    the second shift (crossing the 128-bit lane) is vperm2i128, which can
 *    zero the replaced lane).
 *
 * The running carry C (sum of all previous blocks) is added broadcast to all
 * 4 lanes; the new carry is y[3] == out[i+3].  Remainder (0..3 elements) is
 * handled with a small scalar loop sharing the same carry.
 */
    .text
    .globl prefix_sum
    .type  prefix_sum, @function
    .p2align 4
prefix_sum:
    /* rcx = i, r9 = (n & ~3), r8 = scalar carry (tail only),
       ymm2 = running carry broadcast to 4 lanes, ymm9 = 0 */
    xorl     %ecx, %ecx
    vpxor    %ymm2, %ymm2, %ymm2
    vpxor    %ymm9, %ymm9, %ymm9
    movq     %rdi, %r9
    andq     $-4, %r9

    cmpq     %r9, %rcx               /* any full 4-element blocks? */
    jae      .Ltail

    .p2align 4
.Lvec_loop:
    /* ---- 4-element in-register prefix scan ---- */
    vmovdqu  (%rsi,%rcx,8), %ymm0          /* ymm0 = [e0,e1,e2,e3]            */
    vpermq   $0x90, %ymm0, %ymm1           /* ymm1 = [e0,e0,e1,e2]            */
    vpblendd $0x03, %ymm9, %ymm1, %ymm1    /* ymm1 = [0,e0,e1,e2]             */
    vpaddq   %ymm1, %ymm0, %ymm0           /* ymm0 = [e0, e0+e1, e1+e2, e2+e3]*/
    vperm2i128 $0x08, %ymm0, %ymm0, %ymm1  /* ymm1 = [0, 0, y0, y1]           */
    vpaddq   %ymm1, %ymm0, %ymm0           /* ymm0 = full 4-lane prefix scan  */

    /* ---- add carry from all previous blocks, store, update carry ---- */
    vpaddq   %ymm2, %ymm0, %ymm0           /* ymm0 = out[i .. i+3]            */
    vmovdqu  %ymm0, (%rdx,%rcx,8)
    vpermq   $0xFF, %ymm0, %ymm2           /* carry = broadcast of out[i+3]   */

    addq     $4, %rcx
    cmpq     %r9, %rcx
    jb       .Lvec_loop

.Ltail:
    cmpq     %rdi, %rcx
    jae      .Ldone
    vextracti128 $0, %ymm2, %xmm0          /* xmm0 = [carry, carry]           */
    vmovq    %xmm0, %r8                    /* r8  = scalar carry              */
    .p2align 4
.Ltail_loop:
    addq     (%rsi,%rcx,8), %r8            /* r8 += a[i]                      */
    movq     %r8, (%rdx,%rcx,8)            /* out[i] = r8                     */
    addq     $1, %rcx
    cmpq     %rdi, %rcx
    jb       .Ltail_loop
.Ldone:
    vzeroupper
    ret

    .size prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
