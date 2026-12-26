/* lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)

   System V AMD64: rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx

   Four keys are searched in parallel with AVX2 (one lane per key).
   Per lane: (lo,hi) means "answer in [lo,hi]".  Each of the
   k = floor(log2 n) + 1 iterations halves every span using the strict
   test sorted[mid] < key (so the result is the leftmost index with
   sorted[i] >= key even with duplicates).  A lane whose answer is n
   would gather sorted[n]; mid is therefore clamped to n-1 before every
   gather, which is harmless and leaves such lanes at the stable fixed
   point lo=n, hi=n-1 (they still store lo=n, which is the spec's value).
*/
    .text
    .globl  lower_bound
    .type   lower_bound, @function
    .align  16
lower_bound:
    /* rax = k = floor(log2 n) + 1    (n >= 1 guaranteed) */
    mov     %rdi, %rax
    bsr     %rdi, %rax
    inc     %rax

    /* ymm14 = broadcast n, ymm15 = broadcast(n-1) - kept throughout */
    mov     %rdi, %r10
    dec     %r10
    vmovq   %rdi, %xmm14
    vpbroadcastq %xmm14, %ymm14
    vmovq   %r10, %xmm15
    vpbroadcastq %xmm15, %ymm15

    /* ymm6 = all ones (gather mask / increment); note: a vpgatherqq
       zeroes the mask register it consumed, so it is re-asserted
       inside the loop right after every gather. */
    vpcmpeqq %ymm6, %ymm6, %ymm6

    /* r11 = q (saved for the tail), rdx = number of full 4-key groups */
    mov     %rdx, %r11
    shr     $2, %rdx
    test    %rdx, %rdx
    jz      .Ltail

    /* ---------------- main loop: full groups of 4 keys -------------- */
.Louter:
    vmovdqu (%rcx), %ymm1             /* the four keys */
    vpxor   %xmm2, %xmm2, %xmm2       /* lo = 0 */
    vmovdqa %ymm14, %ymm3             /* hi = n */
    mov     %rax, %r9                 /* inner trip count = k */

.LIL:   /* one branchless binary-search step, shared with the tail path
           (rdx >= 1 on the main path, rdx = -1 on the tail path) */
    vpaddq  %ymm2, %ymm3, %ymm4       /* lo + hi */
    vpsrlq  $1, %ymm4, %ymm4          /* mid = (lo+hi) >> 1 */
    vpcmpgtq %ymm4, %ymm15, %ymm7     /* n-1 > mid ? (clamp test) */
    vpblendvb %ymm7, %ymm4, %ymm15, %ymm4   /* mid = min(mid, n-1) */
    vpgatherqq %ymm6, (%rsi,%ymm4,8), %ymm0 /* vals = sorted[mid] */
    vpcmpeqq %ymm6, %ymm6, %ymm6      /* restore all-ones mask */
    vpcmpgtq %ymm0, %ymm1, %ymm5      /* key > sorted[mid] ? */
    vpaddq  %ymm6, %ymm4, %ymm7       /* mid + 1 */
    vpblendvb %ymm5, %ymm2, %ymm7, %ymm2    /* lo = key>val ? mid+1 : lo */
    vpblendvb %ymm5, %ymm3, %ymm4, %ymm3    /* hi = key>val ? hi    : mid */
    dec     %r9
    jnz     .LIL

    test    %rdx, %rdx
    js      .Ltailstore               /* negative rdx marks the tail path */

    vmovdqu %ymm2, (%r8)              /* store the four answers */
    add     $32, %rcx
    add     $32, %r8
    dec     %rdx
    jnz     .Louter
    /* fall through into the tail (r11 = q still original) */

    /* ---------------- tail: one partial group of r = q & 3 keys ------ */
.Ltail:
    mov     %rax, %rdi                /* save k (rax is about to be used) */
    and     $3, %r11
    jz      .Ldone                    /* q was a multiple of 4 */

    /* guarded scalar loads of the 1..3 remaining keys */
    mov     (%rcx), %r10
    xor     %eax, %eax
    xor     %edx, %edx
    cmp     $2, %r11
    jb      .Lpins
    mov     8(%rcx), %rax
    cmp     $3, %r11
    jb      .Lpins
    mov     16(%rcx), %rdx
.Lpins:
    vpxor   %xmm1, %xmm1, %xmm1       /* missing lanes stay 0 (harmless
                                         filler: clamp keeps their gathers
                                         in range, store mask hides them) */
    vmovq   %r10, %xmm1
    vpinsrq $1, %rax, %xmm1, %xmm1
    vpinsrq $2, %rdx, %xmm1, %xmm1
    vpxor   %xmm2, %xmm2, %xmm2       /* lo = 0 */
    vmovdqa %ymm14, %ymm3             /* hi = n */
    mov     $-1, %rdx                 /* tail flag for the shared exit */
    mov     %rdi, %r9                 /* r9 = k */
    jmp     .LIL

.Ltailstore:
    /* store mask: all-ones in the low r qword lanes */
    vmovq   %r11, %xmm8
    vpbroadcastq %xmm8, %ymm8         /* broadcast r */
    vmovdqa laneIdx(%rip), %ymm9      /* {0,1,2,3} */
    vpcmpgtq %ymm9, %ymm8, %ymm5      /* r > j  ->  lanes 0..r-1 */
    vpmaskmovq %ymm2, %ymm5, (%r8)    /* masked store of the r answers */

.Ldone:
    vzeroupper
    ret
    .size   lower_bound, . - lower_bound

    .section .rodata
    .align 32
laneIdx:
    .quad 0, 1, 2, 3
