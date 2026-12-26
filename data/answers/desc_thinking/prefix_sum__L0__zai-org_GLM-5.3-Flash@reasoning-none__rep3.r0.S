# ---------------------------------------------------------------------------
# void prefix_sum(long n, const long *a, long *out)
#     out[i] = a[0] + a[1] + ... + a[i]
#
# System V AMD64 Linux, GNU assembler, AT&T syntax.
#   %rdi = n, %rsi = a, %rdx = out
#
# Uses AVX2 (no AVX-512), no function calls.
#
# Strategy:
#   * For each block of 4 elements, compute the block-local inclusive scan
#     with a few shuffles (this is independent of the running carry).
#   * Add the broadcast running carry, store the block.
#   * Advance the carry with a single vpaddq -> the serial dependency is
#     just one 1-cycle add per 4 elements.
#   * Remainder (n % 4) is handled with a scalar loop.
# ---------------------------------------------------------------------------

    .text
    .p2align 4
    .globl prefix_sum
    .type  prefix_sum, @function

prefix_sum:
    /* %rdi = n (>=1 per spec), %rsi = a, %rdx = out */
    cmp  $1, %rdi
    jl   .Ldone                     /* defensive: nothing to do for n < 1 */

    vpxor %ymm4, %ymm4, %ymm4       /* carry vector C = [0,0,0,0]          */

    mov   %rdi, %rax
    shr   $2, %rax                  /* number of full 4-element blocks     */
    test  %rax, %rax
    jz    .Ltail

    .p2align 4
.Lvec_loop:
    /* ---- inclusive scan of the 4 loaded elements (carry independent) ---- */
    vmovdqu    (%rsi), %ymm0        /* v = [a0,a1,a2,a3]                   */
    vpsrldq    $8, %ymm0, %ymm1     /* per-128-bit-lane shift: [0,a0,0,a2] */
    vpaddq     %ymm0, %ymm1, %ymm1  /* u = [a0, a0+a1, a2, a2+a3]          */
    vpermq     $0x55, %ymm1, %ymm2  /* broadcast u[1] = c = a0+a1          */
    vperm2i128 $0x08, %ymm2, %ymm2, %ymm2   /* ymm2 = [0,0,c,c]           */
    vpaddq     %ymm2, %ymm1, %ymm1  /* s = [a0, a0+a1, a0+a1+a2, ...+a3]   */

    /* ---- fold in running carry, store, advance carry ---- */
    vpermq     $0xFF, %ymm1, %ymm2  /* B = broadcast(block total)          */
    vpaddq     %ymm4, %ymm1, %ymm0  /* block result = s + C                */
    vmovdqu    %ymm0, (%rdx)
    vpaddq     %ymm2, %ymm4, %ymm4  /* C += block total                    */

    add   $32, %rsi
    add   $32, %rdx
    sub   $1, %rax
    jnz   .Lvec_loop

.Ltail:
    mov   %rdi, %rax
    and   $3, %rax                  /* 0..3 elements left                  */
    jz    .Ldone
    vmovq %xmm4, %r8                /* scalar carry (C is a broadcast vec) */
.Lscalar_loop:
    mov   (%rsi), %rcx              /* a[i]                                */
    add   %rcx, %r8                 /* s += a[i]                           */
    mov   %r8, (%rdx)               /* out[i] = s                          */
    add   $8, %rsi
    add   $8, %rdx
    sub   $1, %rax
    jnz   .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size prefix_sum, .-prefix_sum
