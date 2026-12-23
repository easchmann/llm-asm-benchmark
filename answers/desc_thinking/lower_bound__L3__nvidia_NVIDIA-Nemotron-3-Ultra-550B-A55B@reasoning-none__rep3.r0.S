#include <immintrin.h>

/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * System V AMD64 ABI register mapping:
 *   n      -> RDI
 *   sorted -> RSI
 *   q      -> RDX
 *   keys   -> RCX
 *   idx    -> R8
 */

.globl lower_bound
.type   lower_bound,@function
.align  32
lower_bound:
    /* ------------------------------------------------------------
     * Prologue – save callee-saved registers we will clobber.
     * ---------------------------------------------------------- */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* ------------------------------------------------------------
     * Argument shuffle into callee-saved registers for the main loop.
     * ---------------------------------------------------------- */
    mov     %rdi, %r13        /* r13 = n                         */
    mov     %rsi, %r14        /* r14 = sorted                    */
    mov     %rdx, %r12        /* r12 = q                         */
    mov     %rcx, %rbx        /* rbx = keys                      */
    mov     %r8,  %r15        /* r15 = idx                       */

    /* ------------------------------------------------------------
     * Vectorised lower-bound: process 4 keys per iteration (AVX2).
     * ---------------------------------------------------------- */
    test    %r12, %r12
    jle     .Ldone

    /* r11 = remaining key count */
    mov     %r12, %r11
    sub     $4, %r11
    jl      .Lscalar_loop       /* q < 4 → scalar path             */

.Lvec_loop:
    /* ---- load 4 keys ------------------------------------------------ */
    vmovdqu (%rbx), %ymm0             /* 4 × 64-bit keys */
    add     $32, %rbx                 /* advance keys pointer */

    /* ---- initialise search interval for the 4 keys ------------------ */
    vxorpd  %ymm1, %ymm1, %ymm1       /* lo = 0 */
    vpbroadcastq %r13, %ymm2          /* hi = n */

    /* ==== binary search loop ==== */
.Lbsearch_vec:
    /* mid = (lo + hi) >> 1  (unsigned) */
    vpaddq  %ymm1, %ymm2, %ymm3
    vpsrlq  $1, %ymm3, %ymm3          /* mid indices */

    /* gather sorted[mid] */
    vpxor   %ymm4, %ymm4, %ymm4       /* result buffer */
    vmovdqa %ymm3, %ymm5              /* copy of indices */

    /* ---- 4 scalar loads (no AVX2 64-bit gather) --------------------- */
    vmovq   %xmm3, %rax
    mov     (%r14,%rax,8), %rax
    vmovq   %rax, %xmm4

    vpsrlq  $32, %ymm3, %ymm3
    vmovq   %xmm3, %rax
    mov     (%r14,%rax,8), %rax
    vpinsrq $1, %rax, %ymm4, %ymm4

    vpsrlq  $32, %ymm3, %ymm3
    vmovq   %xmm3, %rax
    mov     (%r14,%rax,8), %rax
    vpinsrq $2, %rax, %ymm4, %ymm4

    vpsrlq  $32, %ymm3, %ymm3
    vmovq   %xmm3, %rax
    mov     (%r14,%rax,8), %rax
    vpinsrq $3, %rax, %ymm4, %ymm4

    /* ---- compare ---------------------------------------------------- */
    vpcmpgtq %ymm0, %ymm4, %ymm4      /* mask = (key > sorted[mid]) */

    /* hi = blendv(hi, mid, mask)   lo = blendv(mid+1, lo, mask) */
    vpaddq  .Lone(%rip), %ymm3, %ymm5 /* mid+1 (ymm3 still holds mid) */
    vblendvpd %ymm4, %ymm5, %ymm1, %ymm1   /* lo */
    vblendvpd %ymm4, %ymm3, %ymm2, %ymm2   /* hi */

    /* any lane still active? */
    vpcmpgtq %ymm2, %ymm1, %ymm4      /* lo < hi ? */
    vptest  %ymm4, %ymm4
    jne     .Lbsearch_vec

    /* ---- store 4 results ------------------------------------------- */
    vmovdqu %ymm1, (%r15)
    add     $32, %r15

    sub     $4, %r11
    jge     .Lvec_loop

    /* ------------------------------------------------------------
     * Scalar cleanup for the last 0-3 keys.
     * ---------------------------------------------------------- */
.Lscalar_loop:
    add     $4, %r11
    je      .Ldone

.Lscalar_one:
    mov     -32(%rbx), %rdi           /* key */
    xor     %rax, %rax                /* lo = 0 */
    mov     %r13, %rdx                /* hi = n */

.Lbin_scalar:
    test    %rdx, %rdx
    jle     .Lstore_scalar
    lea     (%rax,%rdx), %rcx
    shr     %rcx
    mov     (%r14,%rcx,8), %rsi
    cmp     %rsi, %rdi
    cmovg   %rcx, %rax                /* lo = mid+1 */
    cmovle  %rcx, %rdx                /* hi = mid   */
    jmp     .Lbin_scalar

.Lstore_scalar:
    mov     %rax, -32(%r15)
    add     $8, %r15
    dec     %r11
    jne     .Lscalar_one

.Ldone:
    /* ------------------------------------------------------------
     * Epilogue
     * ---------------------------------------------------------- */
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.align  16
.Lone:
    .quad   1, 1, 1, 1

.size   lower_bound, .-lower_bound
