/*
 * lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 * GNU as, AT&T syntax, System V AMD64.  AVX2 only (no AVX-512), no calls.
 *
 * Branchless per-query binary search:
 *   lo = 0, len = n
 *   while (len > 1) { half = len >> 1;
 *                     if (sorted[lo + half - 1] < key) lo += half;
 *                     len -= half; }
 *   result = lo + (sorted[lo] < key ? 1 : 0)
 * The invariant lo + len <= n holds throughout, so every index accessed is
 * <= n-1.  The main loop processes 4 queries per iteration with ymm registers;
 * the remainder queries (q & 3) use the identical scalar algorithm.
 *
 * Important AVX2 detail: vpgatherqq *updates* its mask register, zeroing every
 * element that was successfully gathered.  Since all lanes here always gather
 * successfully, the all-ones mask would be destroyed after the first gather if
 * it were set only once.  Therefore the mask is rebuilt with vpcmpeqd before
 * every gather instruction.
 */

    .section .rodata
.Lone:  .quad   1

    .text
    .globl  lower_bound
    .p2align 4
lower_bound:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp                 /* re-align: 6 pushes leave rsp at 8 mod 16 */

    /* register plan:
     *   rdi = n (kept for the whole function)
     *   r12 = sorted base
     *   rbx = cursor into keys
     *   rbp = cursor into idx
     *   r13 = working length len (reloaded from rdi per batch / key)
     *   r14 = number of full 4-key batches (q >> 2)
     *   r9  = remainder count (q & 3)
     *   rdx, rsi, rcx, rax, r15 = per-level scratch
     */
    mov     %rsi, %r12               /* sorted */
    mov     %rcx, %rbx               /* keys   */
    mov     %r8,  %rbp               /* idx    */
    mov     %rdx, %r9
    and     $3,  %r9                 /* q & 3  */
    mov     %rdx, %r14
    shr     $2,  %r14                /* q >> 2 */

    lea     .Lone(%rip), %rax
    vbroadcastsd (%rax), %ymm7       /* ymm7 = qword 1 in every lane */

.Lmain:
    test    %r14, %r14
    jz      .Ltail

.Lmain_loop:                         /* process queries 4t .. 4t+3 */
    vmovdqu (%rbx), %ymm0            /* ymm0 = keys[4t..4t+3] */
    vpxor   %ymm3, %ymm3, %ymm3      /* ymm3 = lo = 0 (per lane) */
    mov     %rdi, %r13               /* len = n */

.Llevel:                             /* while (len > 1) */
    cmp     $1, %r13
    jbe     .Lfinal
    mov     %r13, %rdx
    shr     $1, %rdx                 /* half = len >> 1 */
    lea     -1(%rdx), %r15           /* half - 1 */
    vmovq   %r15, %xmm5
    vpbroadcastq %xmm5, %ymm5        /* ymm5 = half - 1 (all lanes) */
    vpaddq  %ymm5, %ymm3, %ymm1      /* ymm1 = lo + half - 1 (per lane) */
    vpcmpeqd %ymm6, %ymm6, %ymm6     /* ymm6 = all ones (gather mask) - rebuilt,
                                        since the gather zeroes it on success */
    vpgatherqq %ymm6, (%r12,%ymm1,8), %ymm2   /* ymm2 = sorted[lo + half - 1] */
    vpcmpgtq %ymm2, %ymm0, %ymm4     /* ymm4 = (key > sorted[..]) == (sorted[..] < key), signed */
    vpaddq  %ymm7, %ymm1, %ymm5      /* ymm5 = lo + half (candidate lo when taken) */
    vpblendvb %ymm4, %ymm5, %ymm3, %ymm3   /* lo = mask ? lo + half : lo */
    sub     %rdx, %r13               /* len -= half */
    cmp     $1, %r13
    ja      .Llevel

.Lfinal:                             /* len == 1 here */
    vmovdqa %ymm3, %ymm1             /* ymm1 = lo */
    vpcmpeqd %ymm6, %ymm6, %ymm6     /* rebuild all-ones gather mask */
    vpgatherqq %ymm6, (%r12,%ymm1,8), %ymm2   /* ymm2 = sorted[lo] */
    vpcmpgtq %ymm2, %ymm0, %ymm4     /* sorted[lo] < key ? */
    vpaddq  %ymm7, %ymm1, %ymm5      /* ymm5 = lo + 1 */
    vpblendvb %ymm4, %ymm5, %ymm3, %ymm3   /* result = mask ? lo + 1 : lo */
    vmovdqu %ymm3, (%rbp)            /* store 4 results to idx[4t..4t+3] */
    add     $32, %rbx
    add     $32, %rbp
    dec     %r14
    jnz     .Lmain_loop

.Ltail:                              /* remainder r = q & 3 queries, same algorithm */
    test    %r9, %r9
    jz      .Ldone

.Ltail_loop:
    mov     (%rbx), %rdx             /* key */
    xor     %eax, %eax               /* lo = 0 */
    mov     %rdi, %r13               /* len = n */

.Ltlevel:                            /* while (len > 1) */
    cmp     $1, %r13
    jbe     .Ltfinal
    mov     %r13, %r15
    shr     $1, %r15                 /* half */
    lea     (%rax,%r15), %rsi        /* lo + half */
    mov     -8(%r12,%rsi,8), %rcx    /* sorted[lo + half - 1] */
    cmp     %rdx, %rcx
    cmovl   %rsi, %rax               /* sorted[..] < key -> lo += half */
    sub     %r15, %r13
    cmp     $1, %r13
    ja      .Ltlevel

.Ltfinal:
    xor     %ecx, %ecx
    cmpq    %rdx, (%r12,%rax,8)      /* sorted[lo] < key ? */
    setl    %cl
    movzbl  %cl, %ecx
    add     %rcx, %rax               /* result = lo + (sorted[lo] < key) */
    mov     %rax, (%rbp)
    add     $8, %rbx
    add     $8, %rbp
    dec     %r9
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
