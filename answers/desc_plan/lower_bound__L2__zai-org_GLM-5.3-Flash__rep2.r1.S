/* lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)

   System V AMD64: rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx

   AVX2: four keys searched per vector lane with a branchless binary
   search.  Per lane state (lo,hi) = "answer in [lo,hi]".  Each of the
   k = floor(log2 n) + 1 iterations halves every span with the strict
   test sorted[mid] < key, so the result is the leftmost index with
   sorted[i] >= key (correct with duplicates).  Converged lanes whose
   answer is n (key > all elements) would gather sorted[n]; mid is
   therefore clamped to n-1 before every load, which is harmless for
   every other lane and leaves such lanes at the stable fixed point
   lo = n (the spec's answer).

   All per-lane conditional updates are done with mask arithmetic
   (ALL-ONES masks from vpcmpgtq combined with and/andn), avoiding
   any operand-order-sensitive 4-operand or gather/masked-store
   syntax.  Values are loaded with plain scalar movs. */
    .text
    .globl  lower_bound
    .type   lower_bound, @function
    .align  16
lower_bound:
    /* rax = k = floor(log2 n) + 1   (n >= 1 guaranteed) */
    mov     %rdi, %rax
    bsr     %rdi, %rax
    inc     %rax

    /* ymm15 = broadcast(n-1), kept for the whole routine */
    mov     %rdi, %r10
    dec     %r10
    vmovq   %r10, %xmm15
    vpbroadcastq %xmm15, %ymm15

    /* ymm8[0] = k, kept (rax/rdi get clobbered by the search body) */
    vmovq   %rax, %xmm8
    vpbroadcastq %xmm8, %ymm8

    /* ymm13[0] = q, kept for the tail */
    vmovq   %rdx, %xmm13
    vpbroadcastq %xmm13, %ymm13

    /* ymm6 = all ones (per-lane "true" mask / increment by 1) */
    vpcmpeqq %ymm6, %ymm6, %ymm6

    /* rdx = number of full 4-key groups */
    shr     $2, %rdx
    jz      .Ltail

    /* ---------------- main loop: full groups of 4 keys -------------- */
.Louter:
    vmovdqu (%rcx), %ymm1             /* the four keys */
    vpxor   %ymm2, %ymm2, %ymm2       /* lo = 0 */
    vpaddq  %ymm15, %ymm6, %ymm3      /* hi = n */
    vmovq   %xmm8, %r9                /* inner trip count = k */

.LIL:   /* one branchless search step (shared with the tail path) */
    /* mid = (lo+hi) >> 1, clamped to min(mid, n-1) */
    vpaddq  %ymm2, %ymm3, %ymm4       /* lo + hi */
    vpsrlq  $1, %ymm4, %ymm4          /* mid */
    vpcmpgtq %ymm15, %ymm4, %ymm7     /* mask = (mid > n-1) */
    vpsubq  %ymm15, %ymm4, %ymm10     /* mid - (n-1)   (1 iff mid == n) */
    vpand   %ymm7, %ymm10, %ymm10     /* t = mask ? (mid-(n-1)) : 0 */
    vpsubq  %ymm10, %ymm4, %ymm4      /* mid -= t   (now mid <= n-1) */

    /* vals = sorted[mid] : four scalar loads, built into a vector */
    vextracti128 $1, %ymm4, %xmm11    /* high qword pair */
    vpextrq $0, %xmm4, %rdi
    mov     (%rsi,%rdi,8), %rdi
    vpextrq $1, %xmm4, %r10
    mov     (%rsi,%r10,8), %r10
    vpextrq $0, %xmm11, %r11
    mov     (%rsi,%r11,8), %r11
    vpextrq $1, %xmm11, %rax
    mov     (%rsi,%rax,8), %rax
    vmovq   %rdi, %xmm0
    vpinsrq $1, %r10, %xmm0, %xmm0
    vpinsrq $2, %r11, %xmm0, %xmm0
    vpinsrq $3, %rax, %xmm0, %xmm0    /* ymm0 = sorted[mid] per lane */

    vpcmpgtq %ymm0, %ymm1, %ymm5      /* m = (key > sorted[mid]) ? -1 : 0 */

    /* lo += ((mid+1) - lo) & m   : lo = m ? mid+1 : lo */
    vpaddq  %ymm6, %ymm4, %ymm7       /* mid + 1 */
    vpsubq  %ymm2, %ymm7, %ymm7       /* (mid+1) - lo */
    vpand   %ymm5, %ymm7, %ymm7       /* & m */
    vpaddq  %ymm7, %ymm2, %ymm2       /* lo += */

    /* hi = mid + ((hi - mid) & ~m) : hi = m ? hi : mid */
    vpsubq  %ymm4, %ymm3, %ymm9       /* hi - mid */
    vpandn  %ymm9, %ymm5, %ymm9       /* (hi - mid) & ~m */
    vpaddq  %ymm9, %ymm4, %ymm3       /* hi = mid + ... */

    dec     %r9
    jnz     .LIL

.Lexit:
    test    %rdx, %rdx
    js      .Ltailstore               /* negative rdx marks tail path */

    vmovdqu %ymm2, (%r8)              /* store the four answers */
    add     $32, %rcx
    add     $32, %r8
    dec     %rdx
    jnz     .Louter
    /* fall through into the tail */

    /* ---------------- tail: one partial group of r = q & 3 keys ------ */
.Ltail:
    vmovq   %xmm13, %r11              /* q (was saved at entry) */
    and     $3, %r11
    jz      .Ldone                    /* q was a multiple of 4 */

    /* guarded scalar loads of the 1..3 remaining keys */
    mov     (%rcx), %r10
    xor     %eax, %eax
    xor     %edi, %edi
    cmp     $2, %r11
    jb      .Lpins
    mov     8(%rcx), %rax
    cmp     $3, %r11
    jb      .Lpins
    mov     16(%rcx), %rdi
.Lpins:
    vpxor   %ymm1, %ymm1, %ymm1       /* missing lanes stay 0: harmless
                                         filler (clamp keeps their loads
                                         in range, store skips them) */
    vmovq   %r10, %xmm1
    vpinsrq $1, %rax, %xmm1, %xmm1
    vpinsrq $2, %rdi, %xmm1, %xmm1

    vpxor   %ymm2, %ymm2, %ymm2       /* lo = 0 */
    vpaddq  %ymm15, %ymm6, %ymm3      /* hi = n */
    vmovq   %r11, %xmm12              /* remember r for the store */
    vmovq   %xmm8, %r9                /* r9 = k */
    mov     $-1, %rdx                 /* tail flag for the shared exit */
    jmp     .LIL

.Ltailstore:
    vmovq   %xmm12, %r11
    cmp     $1, %r11
    je      .Lstore1
    cmp     $2, %r11
    je      .Lstore2
    vextracti128 $1, %ymm2, %xmm11
    vpextrq $0, %xmm11, %rax
    mov     %rax, 16(%r8)             /* lane 2 (only when r == 3) */
.Lstore2:
    vpextrq $1, %xmm2, %rax
    mov     %rax, 8(%r8)              /* lane 1 */
.Lstore1:
    vpextrq $0, %xmm2, %rax
    mov     %rax, (%r8)               /* lane 0 */
.Ldone:
    vzeroupper
    ret
    .size   lower_bound, . - lower_bound
