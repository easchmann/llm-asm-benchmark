/* void prefix_sum(long n, const long *a, long *out)
 *
 * rdi = n (>= 1), rsi = a, rdx = out   (System V ABI)
 *
 * out[i] = a[0] + a[1] + ... + a[i]
 *
 * Strategy: process 4 elements per iteration with AVX2.  Within a
 * 256-bit vector the prefix sums are formed with one per-lane
 * shift-add plus a cross-lane broadcast-add:
 *
 *   [x0 x1 | x2 x3]
 *   + per-lane byte shift:   [0 x0 | 0 x2]
 *   = [x0  x0+x1 | x2  x2+x3]
 *   + [0  0 | x0+x1  x0+x1]        (low-lane total into high lane)
 *   = [s0  s1 | s2  s3]
 *
 * The running total is carried between blocks in ymm3, broadcast to
 * all four lanes.  The final n % 4 elements use a scalar loop.
 */

    .text
    .p2align    4
    .globl      prefix_sum
    .type       prefix_sum, @function

prefix_sum:
    endbr64
    xorl    %eax, %eax                  # scalar running sum = 0
    movq    %rdi, %rcx
    shrq    $2, %rcx                    # number of full 4-element blocks
    je      .Ltail                      # n < 4: scalar only

    vpxor   %xmm3, %xmm3, %xmm3         # ymm3 = carry, {0,0,0,0}

    .p2align    4
.Lblock:
    vmovdqu (%rsi), %ymm0               # [x0, x1 | x2, x3]
    vpslldq $8, %ymm0, %ymm1            # [0, x0 | 0, x2]   (per 128-bit lane)
    vpaddq  %ymm1, %ymm0, %ymm0         # [x0, x0+x1 | x2, x2+x3]
    vpermq  $0x55, %ymm0, %ymm1         # [L, L | L, L], L = x0+x1 (low-lane total)
    vperm2i128 $0x08, %ymm1, %ymm1, %ymm1   # [0, 0 | L, L]
    vpaddq  %ymm1, %ymm0, %ymm0         # [s0, s1 | s2, s3] block-local prefix
    vpaddq  %ymm3, %ymm0, %ymm0         # add carry from previous blocks
    vmovdqu %ymm0, (%rdx)
    vpermq  $0xff, %ymm0, %ymm3         # new carry = lane 3, broadcast
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $1, %rcx
    jne     .Lblock

    vmovq   %xmm3, %rax                 # total so far (lane 0 of carry)

.Ltail:
    andq    $3, %rdi                    # remaining elements: n % 4
    je      .Ldone

    .p2align    4
.Lscalar:
    addq    (%rsi), %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    subq    $1, %rdi
    jne     .Lscalar

.Ldone:
    vzeroupper
    ret

    .size   prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
