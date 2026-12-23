/* call-id: 950737 */
/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 * For every 0 <= t < q:
 *     idx[t] = min { i in [0, n] : i == n || sorted[i] >= keys[t] }
 * i.e. the standard lower bound (leftmost position where the key could be
 * inserted into the non-decreasing array `sorted`).
 *
 * Algorithm
 * ---------
 * Four queries are binary-searched in lock step with AVX2: one 64-bit lane
 * of a YMM register holds lo, hi, mid and the key of one query, and
 * sorted[mid] is fetched per lane with a masked vpgatherqq (lanes whose
 * search is finished have their mask bit cleared so they never touch
 * memory).  The search is completely branchless; a lane is done as soon as
 * lo == hi.  Leftover 1..3 queries are handled by a plain scalar branchless
 * binary search.
 *
 * Invariant (per query): the answer always lies in [lo, hi].
 * If sorted[mid] <  key  -> all entries <= mid are < key  -> lo = mid + 1
 * If sorted[mid] >= key  -> answer is <= mid              -> hi = mid
 * mid = lo + (hi - lo) / 2 avoids overflow.
 */

    .text
    .globl  lower_bound
    .type   lower_bound, @function
    .p2align 4
lower_bound:
    /* rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx            */

    push    %rbx
    push    %r13
    mov     %rdx, %r13              /* r13 = q                        */

    vpxor   %ymm7, %ymm7, %ymm7     /* ymm7  = constant zero          */
    vpcmpeqq %ymm7, %ymm7, %ymm10  /* ymm10 = constant all ones (-1) */
    vmovq   %rdi, %xmm15            /* xmm15 = n (broadcast source)   */

    xor     %r9d, %r9d              /* r9 = i, index of next query    */

/* ---- process q queries in groups of four ------------------------------- */
.Lbatch:
    mov     %r13, %rax
    sub     %r9, %rax               /* rax = q - i                    */
    cmp     $4, %rax
    jl      .Ltail

    vmovdqu (%rcx,%r9,8), %ymm0     /* ymm0 = keys[i .. i+3]          */
    vpxor   %ymm1, %ymm1, %ymm1     /* ymm1 = lo = [0,0,0,0]          */
    vpbroadcastq %xmm15, %ymm2      /* ymm2 = hi = [n,n,n,n]          */

    .p2align 4
/* ---- lock-step branchless binary search for the four lanes ------------- */
/* ymm1=lo, ymm2=hi, ymm3=mid, ymm4=hi-lo, ymm5 scratch, ymm6=gathered      */
/* values, ymm7=0, ymm8=active mask, ymm9=cond mask, ymm10=~0,              */
/* ymm11=mid+1, ymm12=~m, ymm0=keys, xmm15=n.                               */
.Lround:
    vpsubq  %ymm1, %ymm2, %ymm4     /* ymm4 = hi - lo                 */
    vptest  %ymm4, %ymm4            /* ZF = 1 iff every lane is 0     */
    jz      .Lstore                 /* all four searches finished     */

    vpsrlq  $1, %ymm4, %ymm5        /* (hi - lo) / 2                  */
    vpaddq  %ymm1, %ymm5, %ymm3     /* ymm3 = mid = lo + (hi-lo)/2    */

    vpcmpeqq %ymm7, %ymm4, %ymm8    /* lanes already finished (hi==lo)*/
    vpxor   %ymm10, %ymm8, %ymm8    /* ymm8 = active-lane mask (~0)   */
    vmovdqa %ymm8, %ymm6            /* gather dst: MSB of lane = mask */
    vpgatherqq %ymm3, (%rsi,%ymm3,8), %ymm6 /* ymm6 = sorted[mid]     */

    vpcmpgtq %ymm6, %ymm0, %ymm9    /* ymm9 = (keys > sorted[mid])    */
    vpand   %ymm8, %ymm9, %ymm9     /* finished lanes force mask = 0  */

    /* lo += (mid+1 - lo) & m     ->  lo = mid+1 where keys > val       */
    vpsubq  %ymm10, %ymm3, %ymm11   /* ymm11 = mid + 1                */
    vpsubq  %ymm1, %ymm11, %ymm5    /* mid + 1 - lo                   */
    vpand   %ymm9, %ymm5, %ymm5
    vpaddq  %ymm5, %ymm1, %ymm1

    /* hi += (mid - hi) & ~m      ->  hi = mid   where keys <= val      */
    vpxor   %ymm9, %ymm10, %ymm12   /* ymm12 = ~m                     */
    vpsubq  %ymm2, %ymm3, %ymm5     /* mid - hi                       */
    vpand   %ymm12, %ymm5, %ymm5
    vpaddq  %ymm5, %ymm2, %ymm2

    jmp     .Lround

.Lstore:
    vmovdqu %ymm1, (%r8,%r9,8)      /* idx[i .. i+3] = final lo       */
    add     $4, %r9
    jmp     .Lbatch

/* ---- leftover 1..3 queries: scalar branchless binarysearch ------------- */
/* rax = lo, rdx = hi, rbx = mid, r10 = value, r11 = key (then mid+1),      */
/* r9 = query index, r13 = q, rsi = sorted, rcx = keys, r8 = idx.           */
.Ltail:
    cmp     %r13, %r9
    jge     .Ldone
    mov     (%rcx,%r9,8), %r11      /* r11 = key                      */
    xor     %eax, %eax              /* rax = lo = 0                   */
    mov     %rdi, %rdx              /* rdx = hi = n                   */
.Lsrch:
    cmp     %rdx, %rax
    jge     .Lsave                  /* lo == hi -> answer found       */
    mov     %rdx, %rbx
    sub     %rax, %rbx
    shr     $1, %rbx
    add     %rax, %rbx              /* rbx = mid = lo + (hi-lo)/2     */
    mov     (%rsi,%rbx,8), %r10     /* r10 = sorted[mid]              */
    cmp     %r11, %r10
    lea     1(%rbx), %r11           /* mid + 1 (does not touch flags) */
    cmovl   %r11, %rax              /* val <  key: lo = mid + 1       */
    cmovge  %rbx, %rdx              /* val >= key: hi = mid           */
    jmp     .Lsrch
.Lsave:
    mov     %rax, (%r8,%r9,8)       /* idx[i] = lo                    */
    inc     %r9
    jmp     .Ltail

.Ldone:
    vzeroupper
    pop     %r13
    pop     %rbx
    ret

    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
