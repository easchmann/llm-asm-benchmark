/*
 * lower_bound.S -- GNU as, AT&T syntax, x86-64 (System V ABI, Linux).
 *
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 *   idx[t] = min { i in [0, n] : i == n or sorted[i] >= keys[t] }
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
 * Every lane runs the same fixed number of iterations, ceil(log2(n)),
 * computed once per chunk from n; len at most halves per step, so after
 * that many steps all lanes have len <= 1.  Probes are confined to
 * [0, n-1]: base+half-1 is in-bounds by the loop invariant, probes of
 * converged lanes (half == 0) may compute -1 when base == 0 and are
 * clamped to >= 0 on the fly (using only AVX2 vpcmpgtq/vpandn).
 * Leftover keys (q % 4) are handled by the scalar twin of the search.
 *
 * FIX vs. previous version: the gathers now use the SAME register as both
 * the mask operand and the destination operand, pre-filled with all ones.
 * Whether the assembler orders gather operands as 'dest, mem, mask' or
 * 'mask, mem, dest', the instruction then means exactly the same thing:
 * the all-ones mask selects every lane and the register ends up holding
 * sorted[probe] for all four lanes.  The index register is always a third,
 * separate register, as the ISA requires index != destination.  The broken
 * build had mask and destination as two different registers in the wrong
 * slots, so the comparisons ran against a stale scratch register instead
 * of the gathered data.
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

    vpxor    %xmm8, %xmm8, %xmm8        /* ymm8  = 0                       */
    vpcmpeqq %ymm15, %ymm15, %ymm15     /* ymm15 = all ones (-1 per lane)  */

.Lchunk:                                /* ---- 4 keys per iteration ----  */
    cmp     $4, %r9
    jb      .Ltail                      /* fewer than 4 keys left          */

    vmovdqu  (%rcx), %ymm0              /* ymm0 = keys[0..3]               */
    add      $32, %rcx
    vpxor    %xmm1, %xmm1, %xmm1        /* ymm1 = base = 0 (per lane)      */
    vmovq    %r10, %xmm2
    vpbroadcastq %xmm2, %ymm6           /* ymm6 = len = n  (per lane)      */

    /* loop count k = ceil(log2(n)) iterations; 0 when n == 1 */
    lea      -1(%r10), %rax
    xor      %r11, %r11
    test     %rax, %rax
    jz       .Lvfinal
    bsr      %rax, %r11
    inc      %r11

.Lvbody:
    vpsrlq   $1, %ymm6, %ymm2           /* ymm2 = half = len >> 1          */
    vpaddq   %ymm1, %ymm2, %ymm3        /* base + half                     */
    vpaddq   %ymm3, %ymm15, %ymm3       /* idx  = base + half - 1          */
    vpcmpgtq %ymm3, %ymm8, %ymm4        /* ymm4 = (idx < 0) ? ~0 : 0       */
    vpandn   %ymm3, %ymm4, %ymm3        /* clamp idx to >= 0               */
    vpcmpeqq %ymm5, %ymm5, %ymm5        /* ymm5 = all ones; serves as both
                                            gather mask and destination    */
    vpgatherqq %ymm5, (%rsi,%ymm3,8), %ymm5   /* ymm5 = sorted[idx]       */
    vpcmpgtq %ymm5, %ymm0, %ymm4        /* ymm4 = key > sorted[idx] ?~0:0  */
    vpand    %ymm4, %ymm2, %ymm7        /* half & go-right mask            */
    vpaddq   %ymm7, %ymm1, %ymm1        /* base += half & mask             */
    vpandn   %ymm2, %ymm4, %ymm7        /* half & ~mask                    */
    vpsubq   %ymm2, %ymm6, %ymm9        /* len - half                      */
    vpand    %ymm4, %ymm9, %ymm9        /* (len-half) & mask               */
    vpaddq   %ymm7, %ymm9, %ymm6        /* len = ((len-half)&m)|(half&~m)  */
    dec      %r11
    jnz      .Lvbody

.Lvfinal:
    vpcmpeqq %ymm5, %ymm5, %ymm5        /* ymm5 = all ones (mask & dest)   */
    vpgatherqq %ymm5, (%rsi,%ymm1,8), %ymm5   /* ymm5 = sorted[base]      */
    vpcmpgtq %ymm5, %ymm0, %ymm4        /* key > sorted[base] ? ~0 : 0     */
    vpsrlq   $63, %ymm4, %ymm4          /* ... as 0/1 per lane             */
    vpaddq   %ymm4, %ymm1, %ymm1        /* result = base + (v < key)       */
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
