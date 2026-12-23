/*
 * lower_bound.S -- GNU as, AT&T syntax, x86-64 (System V ABI, Linux).
 *
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 *   idx[t] = min { i in [0, n] : i == n or sorted[i] >= keys[t }   (per key t)
 *
 * Algorithm (branchless binary search, identical for scalar and vector):
 *   base = 0; len = n;
 *   loop: half = len >> 1;
 *         if (sorted[base + half - 1] < key) { base += half; len -= half; }
 *         else                               { len = half; }
 *   until len <= 1illar;
 *   idx = base + (sorted[base] < key ? 1 : 0);
 *
 * The loop invariant base + len <= n keeps every probe in [0, n-1]; len
 * never falls below 1; ceil(log2(n)) iterations carry every lane to len<=1.
 *
 * Two fixes versus the crashing previous version:
 *  1) The AVX2 vector path is now behind a runtime CPUID/XGETBV gate
 *     (AVX2 + OSXSAVE + YMM state in XCR0).  Machines or environments
 *     that cannot execute it take the pure-scalar path, so no #UD/SIGILL
 *     can come from vector instructions.
 *  2) AVX2 gathers no longer use mask == destination == all-ones.  Mask
 *     and destination are distinct registers and both preloaded with
 *     all ones; after the gather exactly one of the two holds the data
 *     (the other is the zeroed mask), so `vpor` yields the gathered
 *     vector no matter which operand slot the assembler maps to mask
 *     vs. destination.  The VSIB index register never overlaps
 *     destination/mask (an encoding that raises #UD).
 */

    .text
    .globl  lower_bound
    .type   lower_bound, @function
    .p2align 4
lower_bound:
    /* rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx            */
    push    %r14
    push    %r13
    push    %r12
    push    %rbx

    /* Stash args first: CPUID clobbers eax, ebx, ecx, edx.            */
    mov     %rdi, %r10                  /* r10 = n (constant)              */
    mov     %rdx, %r9                   /* r9  = keys remaining            */
    mov     %rcx, %r11                  /* r11 = keys pointer              */
    /* rsi = sorted and r8 = idx are not touched by CPUID.              */

    /* ---- Feature gate: AVX2 and OS-managed YMM state ----            */
    xor     %eax, %eax
    cpuid                               /* eax = highest standard leaf     */
    cmp     $7, %eax
    jb      .Lscalar_path
    mov     $1, %eax
    cpuid                               /* ecx bit 27 = OSXSAVE            */
    test    $0x08000000, %ecx
    jz      .Lscalar_path
    mov     $7, %eax
    xor     %ecx, %ecx
    cpuid                               /* ebx bit 5 = AVX2                */
    test    $0x20, %ebx
    jz      .Lscalar_path
    xor     %ecx, %ecx
    xgetbv                              /* XCR0: SSE (bit1) + YMM (bit2)   */
    and     $0x6, %eax
    cmp     $0x6, %eax
    jne     .Lscalar_path

    /* ================= AVX2 path: 4 keys per chunk =================  */
    test    %r10, %r10                  /* defensive: n == 0               */
    jz      .Lnzero

    vpxor    %xmm8, %xmm8, %xmm8        /* ymm8  = 0                       */
    vpcmpeqq %ymm15, %ymm15, %ymm15     /* ymm15 = all ones (= -1/lane)    */

    /* iteration count k = floor(log2(n-1)) + 1  (0 for n == 1)         */
    lea     -1(%r10), %rax
    xor     %r13, %r13
    test    %rax, %rax
    jz      .Lkdone
    bsr     %rax, %r13
    inc     %r13
.Lkdone:
.Lchunk:
    cmp     $4, %r9
    jb      .Ltail                      /* fewer than 4 keys left          */

    vmovdqu  (%r11), %ymm0              /* ymm0 = keys[0..3]               */
    add      $32, %r11
    vpxor    %xmm1, %xmm1, %xmm1        /* ymm1 = base = 0                 */
    vmovq    %r10, %xmm2
    vpbroadcastq %xmm2, %ymm6           /* ymm6 = len = n                  */
    mov      %r13, %r12                 /* countdown = k                   */
.Lvloop:
    vpsrlq   $1, %ymm6, %ymm2           /* half = len >> 1                 */
    vpaddq   %ymm2, %ymm1, %ymm3        /* base + half                     */
    vpaddq   %ymm15, %ymm3, %ymm3       /* idx  = base + half - 1          */
    vpcmpgtq %ymm3, %ymm8, %ymm4        /* m    = (idx < 0) lane mask      */
    vpandn   %ymm3, %ymm4, %ymm3        /* clamp idx to >= 0               */
                                         /* (only possible when idx == -1)  */
    vpcmpeqq %ymm5, %ymm5, %ymm5        /* ymm5 = ones                     */
    vpcmpeqq %ymm7, %ymm7, %ymm7        /* ymm7 = ones                     */
    vpgatherqq %ymm7, (%rsi,%ymm3,8), %ymm5
    vpor     %ymm5, %ymm7, %ymm4        /* ymm4 = sorted[idx]              */
                                         /* data survives in ONE of the     */
                                         /* two; the other is post-gather 0 */
    vpcmpgtq %ymm4, %ymm0, %ymm9        /* m2   = key > sorted[idx]        */

    vpand    %ymm2, %ymm9, %ymm7        /* half & m2                       */
    vpaddq   %ymm7, %ymm1, %ymm1        /* base += half & m2               */
    vpsubq   %ymm2, %ymm6, %ymm3        /* len - half                      */
    vpand    %ymm3, %ymm9, %ymm3        /* (len - half) & m2               */
    vpandn   %ymm2, %ymm9, %ymm7        /* half & ~m2                      */
    vpor     %ymm3, %ymm7, %ymm6        /* len = ((len-half)&m2)           */
                                         /*      |  (half&~m2)              */
    dec      %r12
    jnz      .Lvloop

.Lvfinal:
    vpcmpeqq %ymm5, %ymm5, %ymm5        /* ones                            */
    vpcmpeqq %ymm7, %ymm7, %ymm7        /* ones                            */
    vpgatherqq %ymm7, (%rsi,%ymm1,8), %ymm5   /* sorted[base], all in-range*/
    vpor     %ymm5, %ymm7, %ymm4        /* ymm4 = sorted[base]             */
    vpcmpgtq %ymm4, %ymm0, %ymm9        /* key > sorted[base] ? ~0 : 0     */
    vpsrlq   $63, %ymm9, %ymm9          /* ... as 0/1 per lane             */
    vpaddq   %ymm9, %ymm1, %ymm1        /* result = base + (v < key)       */
    vmovdqu  %ymm1, (%r8)               /* store 4 results                 */
    add      $32, %r8
    sub      $4, %r9
    jmp      .Lchunk

.Lscalar_path:                          /* === no usable AVX2: all scalar === */
    test    %r10, %r10
    jz      .Lnzero
    jmp     .Ltail

.Lnzero:                                /* defensive: n == 0 -> all idx 0  */
    xor     %eax, %eax
.Ln0_loop:
    test    %r9, %r9
    jz      .Ldone
    mov     %rax, (%r8)
    add     $8, %r8
    dec     %r9
    jnz     .Ln0_loop
    jmp     .Ldone

.Ltail:                                 /* === scalar, q and 0..3 remain === */
    test    %r9, %r9
    jz      .Ldone
.Ltail_key:
    mov     (%r11), %rdi                /* key                             */
    add     $8, %r11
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

    .section .note.GNU-stack,"",@progbits
