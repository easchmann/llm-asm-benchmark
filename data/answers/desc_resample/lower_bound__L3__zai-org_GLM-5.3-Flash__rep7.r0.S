/* lower_bound.S
 *
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * For each key, computes the index of the first element of sorted (non-decreasing)
 * that is >= key, or n if none exists, and stores it in idx.
 *
 * Strategy:
 *   - Vector path: process 4 keys at a time with AVX2. All four keys share the
 *     same "remaining length" of the binary search, so a single scalar loop
 *     counter drives the loop while the base (candidate) index is a vector.
 *     Reads of sorted[] at per-lane varying positions use VPGATHERQQ.
 *   - Scalar tail: a branchless-ish binary search for the last 0..3 keys.
 *
 * Algorithm (branchless lower bound), per key:
 *   base = 0, len = n
 *   while (len > 1) {
 *       half = len >> 1
 *       if (sorted[base + half - 1] < key) base += half   // answer in upper part
 *       len -= half
 *   }
 *   result = base + (sorted[base] < key)
 *
 * GNU assembler, AT&T syntax, System V AMD64 ABI, leaf function.
 */

    .text
    .globl lower_bound
    .type  lower_bound, @function
    .p2align 4
lower_bound:
    /* Args: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx */
    push %rbx

    /* rbx = one-past-end of keys */
    lea  (%rcx,%rdx,8), %rbx

    /* ymm15 = vector of 1s (used for "-1" implicit double-broadcast trick
       and for converting the comparison mask into 0/1 for the final step) */
    mov  $1, %rax
    vmovq %rax, %xmm15
    vpbroadcastq %xmm15, %ymm15

.Lmain:
    /* Dispatch: 4 keys at a time while at least 4 remain (rbx - rcx >= 32) */
    lea  -32(%rbx), %rax
    cmp  %rax, %rcx
    jbe  .Lvec
    cmp  %rbx, %rcx
    jae  .Ldone
    jmp  .Lscalar

/* ---------------- Vector path: 4 keys per iteration ---------------- */
.Lvec:
    vmovdqu (%rcx), %ymm5            /* ymm5  = keys[0..3] */
    add  $32, %rcx
    vpxor %ymm4, %ymm4, %ymm4        /* ymm4  = base = 0,0,0,0 */
    mov  %rdi, %r10                  /* r10   = len (same for all lanes) */

.Lv_loop:
    cmp  $1, %r10
    jbe  .Lv_finish                  /* while (len > 1) */

    /* half = len >> 1, broadcast to ymm3 */
    mov  %r10, %rax
    shr  $1, %rax
    vmovq %rax, %xmm3
    vpbroadcastq %xmm3, %ymm3

    /* gather sorted[base + half - 1] */
    vpaddq %ymm3, %ymm4, %ymm2       /* base + half */
    vpsubq %ymm15, %ymm2, %ymm2      /* index = base + half - 1 */
    vpcmpeqd %ymm6, %ymm6, %ymm6     /* gather mask = all lanes enabled */
    vpgatherqq (%rsi,%ymm2,8), %ymm1, %ymm6

    /* active = (t < key) i.e. key > t (signed) */
    vpcmpgtq %ymm1, %ymm5, %ymm6

    /* base += half & active */
    vpand %ymm3, %ymm6, %ymm2
    vpaddq %ymm2, %ymm4, %ymm4

    sub %rax, %r10                   /* len -= half */
    jmp .Lv_loop

.Lv_finish:
    /* len == 1: finish per lane with base += (sorted[base] < key) */
    vpcmpeqd %ymm6, %ymm6, %ymm6
    vpgatherqq (%rsi,%ymm4,8), %ymm1, %ymm6
    vpcmpgtq %ymm1, %ymm5, %ymm6
    vpand %ymm15, %ymm6, %ymm2       /* 1 where t < key, else 0 */
    vpaddq %ymm2, %ymm4, %ymm4

    vmovdqu %ymm4, (%r8)
    add  $32, %r8
    jmp  .Lmain

/* ---------------- Scalar path: 1..3 remaining keys ---------------- */
.Lscalar:
    mov  (%rcx), %r9                 /* r9 = key */
    xor  %r11d, %r11d                /* r11 = base = 0 */
    mov  %rdi, %r10                  /* r10 = len = n */

.Ls_loop:
    cmp  $1, %r10
    jbe  .Ls_finish

    mov  %r10, %rdx
    shr  $1, %rdx                    /* rdx = half */

    /* t = sorted[base + half - 1] */
    lea  -1(%r11,%rdx), %rax
    mov  (%rsi,%rax,8), %rax
    cmp  %r9, %rax                   /* t - key (signed) */
    jge  .Ls_skip
    add  %rdx, %r11                  /* t < key: base += half */
.Ls_skip:
    sub  %rdx, %r10                  /* len -= half */
    jmp  .Ls_loop

.Ls_finish:
    /* base += (sorted[base] < key) */
    mov  (%rsi,%r11,8), %rax
    cmp  %r9, %rax
    jge  .Ls_store
    inc  %r11
.Ls_store:
    mov  %r11, (%r8)
    add  $8, %rcx
    add  $8, %r8
    jmp  .Lmain

.Ldone:
    vzeroupper
    pop  %rbx
    ret
    .size lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
