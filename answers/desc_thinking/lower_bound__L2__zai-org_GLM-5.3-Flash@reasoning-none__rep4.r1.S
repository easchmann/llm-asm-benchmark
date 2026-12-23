/*
 * lower_bound.S -- GNU as, AT&T syntax, x86-64 (System V ABI, Linux).
 *
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 *   for each t in [0, q):
 *       idx[t] = min { i in [0, n] : i == n or sorted[i] >= keys[t] }
 *
 * Algorithm (branchless binary search):
 *   base = 0; len = n;
 *   while (len > 1) {
 *       half = len >> 1;
 *       if (sorted[base + half - 1] < key) { base += half; len -= half; }
 *       else                                 len  = half;
 *   }
 *   result = base + (sorted[base] < key ? 1 : 0);
 *
 * The vector path runs this search for 4 keys at once (AVX2 vpgatherqq).
 * Each lane keeps its own base/len; every lane's len at most halves per
 * iteration, so ceil(log2(n)) iterations suffice and the loop count is
 * computed once from n.  Lanes that converge early hit len <= 1; for those
 * the probe index becomes base-1, which can be -1 when base == 0, so the
 * probe is clamped to >= 0 before the gather.
 * IMPORTANT: the clamp must use AVX2-only instructions (vpcmpgtq + vpandn).
 * The previous version used VPMAXSQ, which is an AVX-512F instruction and
 * caused SIGILL on machines without AVX-512.
 * Every gathered index is kept inside [0, n-1], so no access can go out of
 * bounds.  Leftover keys (q % 4) are done with the scalar twin.
 *
 * Register use: rsi = sorted, rcx = keys cursor, r8 = idx cursor,
 * r9 = keys remaining, r10 = n, rax/r11 = scratch/counter,
 * rbx/r12-r14 = scalar temps (saved).  Only caller-saved vector registers
 * are used.
 */

    .text
    .globl  lower_bound
    .type   lower_bound, @function
    .p2align 4
lower_bound:
    /* args: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx */
    push    %r14
    push    %r13
    push    %r12
    push    %rbx

    mov     %rdi, %r10                  /* r10 = n (constant)              */
    mov     %rdx, %r9                   /* r9  = keys still to process     */

    test    %r10, %r10                  /* defensive: n == 0 -> all idx 0  */
    jz      .Lnzero

    vpcmpeqq %ymm15, %ymm15, %ymm15     /* ymm15 = all ones (mask == -1)   */
    vpxor    %xmm8, %xmm8, %xmm8        /* ymm8  = 0                       */

.Lchunk:                                /* ---- 4 keys per iteration ----  */
    cmp     $4, %r9
    jb      .Ltail                      /* fewer than 4 keys left          */

    vmovdqu (%rcx), %ymm0               /* ymm0 = keys[0..3]               */
    add     $32, %rcx
    vpxor   %xmm1, %xmm1, %xmm1         /* ymm1 = base = 0 (per lane)      */
    vmovq   %r10, %xmm2
    vpbroadcastq %xmm2, %ymm6           /* ymm6 = len = n  (per lane)      */

    /* loop count k = ceil(log2(n)) iterations; 0 when n == 1 */
    lea     -1(%r10), %rax
    xor     %r11, %r11
    test    %rax, %rax
    jz      .Lvfinal
    bsr     %rax, %r11
    inc     %r11

.Lvbody:
    vpsrlq   $1, %ymm6, %ymm2           /* ymm2 = half = len >> 1          */
    vpaddq   %ymm1, %ymm2, %ymm3        /* base + half                     */
    vpaddq   %ymm3, %ymm15, %ymm3       /* idx  = base + half - 1          */
    vpcmpgtq %ymm3, %ymm8, %ymm13       /* ymm13 = (0 > idx) ? -1 : 0      */
    vpandn   %ymm3, %ymm13, %ymm3       /* clamp idx to >= 0 (AVX2 only)   */
    vpgatherqq %ymm15, (%rsi,%ymm3,8), %ymm4    /* ymm4 = sorted[idx]      */
    vpcmpgtq %ymm4, %ymm0, %ymm5        /* ymm5 = key > sorted[idx] ?-1:0  */
    vpand    %ymm5, %ymm2, %ymm7        /* half & go-right mask            */
    vpaddq   %ymm7, %ymm1, %ymm1        /* base += half & mask             */
    vpandn   %ymm2, %ymm5, %ymm7        /* half & ~mask                    */
    vpsubq   %ymm2, %ymm6, %ymm9        /* len - half                      */
    vpand    %ymm5, %ymm9, %ymm9        /* (len-half) & mask               */
    vpaddq   %ymm7, %ymm9, %ymm6        /* len = ((len-half)&mask)|(half&~mask) */
    dec      %r11
    jnz      .Lvbody

.Lvfinal:
    vpgatherqq %ymm15, (%rsi,%ymm1,8), %ymm4    /* ymm4 = sorted[base]     */
    vpcmpgtq %ymm4, %ymm0, %ymm5        /* key > sorted[base] ? -1 : 0     */
    vpsrlq   $63, %ymm5, %ymm5          /* ... as 0/1 per lane             */
    vpaddq   %ymm5, %ymm1, %ymm1        /* result = base + (v < key)       */
    vmovdqu  %ymm1, (%r8)               /* store 4 results                 */
    add      $32, %r8
    sub      $4, %r9
    jmp      .Lchunk

.Lnzero:                                /* (defensive) n == 0: idx[t] = 0  */
    xor     %eax, %eax
.Ln0_loop:
    test    %r9, %r9
    jz      .Ldone
    mov     %rax, (%r8)
    add     $8, %r8
    dec     %r9
    jnz     .Ln0_loop

.Ltail:                                 /* ---- 0..3 leftover keys ----    */
    test    %r9, %r9
    jz      .Ldone
.Ltail_key:
    mov     (%rcx), %rdi                /* key                             */
    add     $8, %rcx
    xor     %edx, %edx                  /* base = 0                        */
    mov     %r10, %rax                  /* len = n                         */
    cmp     $1, %rax
    jbe     .Lsfin
.Lsloop:
    mov     %rax, %rbx
    shr     $1, %rbx                    /* half = len >> 1                 */
    lea     -1(%rbx), %r12
    add     %rdx, %r12                  /* idx  = base + half - 1          */
    lea     (%rdx,%rbx), %r13           /* base + half                     */
    mov     %rax, %r14
    sub     %rbx, %r14                  /* len - half                      */
    cmp     %rdi, (%rsi,%r12,8)         /* flags: sorted[idx] - key        */
    cmovl   %r13, %rdx                  /* go right: base += half          */
    cmovl   %r14, %rax                  /*           len  -= half          */
    cmovge  %rbx, %rax                  /* go left:  len  =  half          */
    cmp     $1, %rax
    ja      .Lsloop
.Lsfin:
    cmp     %rdi, (%rsi,%rdx,8)         /* sorted[base] < key ?            */
    jge     .Lsout
    inc     %rdx
.Lsout:
    mov     %rdx, (%r8)
    add     $8, %r8
    dec     %r9
    jnz     .Ltail_key

.Ldone:
    pop     %rbx
    pop     %r12
    pop     %r13
    pop     %r14
    ret

    .size   lower_bound, .-lower_bound
