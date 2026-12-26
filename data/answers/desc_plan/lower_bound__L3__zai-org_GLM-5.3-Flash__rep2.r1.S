/* void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 * System V AMD64: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * Branchless lane-wise binary search, 4 keys per YMM register.
 * Per lane: lo (start of interval), len (interval length), invariant lo+len <= n.
 * Each step: half = len>>1; mid = lo+half;
 *   key > sorted[mid]  ->  lo = mid+1, len = len - half - 1
 *   else               ->  len = half
 * Fixed iteration count floor(log2(n))+1; lanes that empty early are masked off
 * and their probe index is clamped to n-1 so no out-of-bounds load ever happens.
 * Scalar tail loop handles q & 3 remaining keys with the same algorithm.     */

    .text
    .globl lower_bound
    .type  lower_bound, @function

lower_bound:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    /* rbx = number of full 4-key blocks = q >> 2 */
    mov  %rdx, %rbx
    shr  $2, %rbx
    /* r12 = tail key count = q & 3 */
    mov  %rdx, %r12
    and  $3, %r12
    /* r9 = ITER = floor(log2(n)) + 1   (n >= 1 guaranteed) */
    bsr  %rdi, %r9
    inc  %r9

    /* ymm4 = broadcast n (ymmN), ymm5 = broadcast 1 (ymmONE), ymm6 = 0 */
    vmovq        %rdi, %xmm0
    vpbroadcastq %xmm0, %ymm4
    mov  $1, %rax
    vmovq        %rax, %xmm0
    vpbroadcastq %xmm0, %ymm5
    vpxor        %ymm6, %ymm6, %ymm6

    /* ---------------- main loop: 4 keys per block ---------------- */
    test %rbx, %rbx
    jz   .Ltail

.Lblock:
    vmovdqu   (%rcx), %ymm0          /* ymm0 = ymmKEY (4 keys) */
    vpxor     %ymm1, %ymm1, %ymm1    /* ymm1 = ymmLO  = 0 */
    vmovdqa   %ymm4, %ymm2           /* ymm2 = ymmLEN = n */
    mov  %r9, %r14

.Liter:
    vpsrlq $1, %ymm2, %ymm8          /* ymm8  = ymmSTEP = LEN >> 1 */
    vpaddq %ymm8, %ymm1, %ymm9       /* ymm9  = ymmMID  = LO + STEP */

    /* ---- gather sorted[mid_i] lane by lane ---- */
    vextracti128 $0, %ymm9, %xmm10   /* mid lanes 0,1 */
    vextracti128 $1, %ymm9, %xmm11   /* mid lanes 2,3 */
    vmovq   %xmm10, %r10
    vpextrq $1, %xmm10, %r11
    vmovq   %xmm11, %r13
    vpextrq $1, %xmm11, %r15

    /* clamp probe index to n-1 (only inactive lanes can reach n) */
    mov  %rdi, %rax
    dec  %rax
    cmp  %rdi, %r10
    cmovae %rax, %r10
    mov  %rdi, %rax
    dec  %rax
    cmp  %rdi, %r11
    cmovae %rax, %r11
    mov  %rdi, %rax
    dec  %rax
    cmp  %rdi, %r13
    cmovae %rax, %r13
    mov  %rdi, %rax
    dec  %rax
    cmp  %rdi, %r15
    cmovae %rax, %r15

    mov  (%rsi,%r10,8), %r10         /* sorted[mid0] */
    mov  (%rsi,%r11,8), %r11         /* sorted[mid1] */
    mov  (%rsi,%r13,8), %r13         /* sorted[mid2] */
    mov  (%rsi,%r15,8), %r15         /* sorted[mid3] */

    vmovq   %r10, %xmm10
    vpinsrq $1, %r11, %xmm10, %xmm10
    vmovq   %r13, %xmm11
    vpinsrq $1, %r15, %xmm11, %xmm11
    vinserti128 $1, %xmm11, %ymm10, %ymm3   /* ymm3 = ymmVAL */

    /* ---- lane-wise decide and update ---- */
    vpcmpgtq %ymm3, %ymm0, %ymm10    /* ymm10 = T   = (KEY > VAL) */
    vpcmpgtq %ymm6, %ymm2, %ymm11    /* ymm11 = POS = (LEN > 0) */
    vpand    %ymm11, %ymm10, %ymm10  /* T &= POS (kill finished lanes) */

    vpaddq   %ymm5, %ymm9, %ymm9     /* MID + 1 */
    vpblendvb %ymm10, %ymm9, %ymm1, %ymm1   /* LO  = T ? MID+1 : LO */

    vpsubq   %ymm8, %ymm2, %ymm12    /* LEN - STEP */
    vpsubq   %ymm5, %ymm12, %ymm12   /* LEN - STEP - 1 */
    vpblendvb %ymm10, %ymm12, %ymm8, %ymm2  /* LEN = T ? LEN-STEP-1 : STEP */

    dec  %r14
    jnz  .Liter

    vmovdqu %ymm1, (%r8)             /* store 4 results to idx */
    add  $32, %rcx
    add  $32, %r8
    dec  %rbx
    jnz  .Lblock

    /* ---------------- scalar tail: q & 3 keys ---------------- */
.Ltail:
    test %r12, %r12
    jz   .Ldone
.Ltail_loop:
    mov  (%rcx), %rax                /* key */
    xor  %r10, %r10                  /* lo = 0 */
    mov  %rdi, %r11                  /* len = n */
.Lssearch:
    test %r11, %r11
    je   .Lsdone
    mov  %r11, %r13
    shr  $1, %r13                    /* half = len >> 1 */
    lea  (%r10,%r13), %r15           /* mid = lo + half */
    cmp  (%rsi,%r15,8), %rax         /* key vs sorted[mid] */
    jg   .Lstaken                    /* key > sorted[mid] : taken */
    mov  %r13, %r11                  /* not taken: len = half */
    jmp  .Lssearch
.Lstaken:
    lea  1(%r15), %r10               /* taken: lo = mid + 1 */
    sub  %r13, %r11                  /*        len -= half */
    dec  %r11                        /*        len -= 1 */
    jmp  .Lssearch
.Lsdone:
    mov  %r10, (%r8)                 /* store result */
    add  $8, %rcx
    add  $8, %r8
    dec  %r12
    jnz  .Ltail_loop

.Ldone:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

    .size lower_bound, .-lower_bound
