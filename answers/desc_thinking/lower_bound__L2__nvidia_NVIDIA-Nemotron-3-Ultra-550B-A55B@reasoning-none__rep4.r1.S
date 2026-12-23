#include <immintrin.h>

.text
.globl lower_bound
.type lower_bound, @function
.align 16
lower_bound:
    /*------------------------------------------------------------
     * System V AMD64 ABI register usage on entry:
     *   RDI = n        (size of sorted array)
     *   RSI = sorted   (pointer to sorted array, 8-byte elements)
     *   RDX = q        (number of queries)
     *   RCX = keys     (pointer to queries array)
     *   R8  = idx      (pointer to output indices)
     *----------------------------------------------------------*/

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15        # r15 = n
    movq    %rsi, %r14        # r14 = sorted
    movq    %rdx, %r13        # r13 = q
    movq    %rcx, %r12        # r12 = keys
    movq    %r8,  %r11        # r11 = idx

    testq   %r13, %r13
    jle     .Ldone            # q <= 0 (should not happen per spec, but safe)

    /*------------------------------------------------------------
     * Vectorised loop: process 4 keys at a time with AVX2.
     *------------------------------------------------------------*/
    movq    %r13, %rax
    shrq    $2, %rax          # rax = q / 4
    testq   %rax, %rax
    je      .Lscalar_loop     # fewer than 4 queries -> scalar fallback

.Lvec_loop:
    /* Load 4 keys (64-bit each) into ymm0 */
    vmovdqu (%r12), %ymm0
    addq    $32, %r12

    /* Initialise search interval for the four lanes:
     * ymm1 = low  = 0
     * ymm2 = high = n
     */
    vpxor   %ymm1, %ymm1, %ymm1
    vmovd   %r15d, %xmm2
    vpbroadcastd %xmm2, %ymm2

    /* Binary search loop */
.Lvec_binsearch:
    /* active = (high > low) */
    vpcmpgtd %ymm1, %ymm2, %ymm3
    vptest  %ymm3, %ymm3
    jz      .Lvec_store       # all lanes finished

    /* mid = (low + high) >> 1 (unsigned) */
    vpaddd  %ymm1, %ymm2, %ymm4
    vpsrld  $1, %ymm4, %ymm4          # ymm4 = mid

    /* Gather sorted[mid] for the four lanes (emulated with scalar loads).
     * Indices are 32-bit, values are 64-bit.
     */
    vmovd   %xmm4, %eax               # lane 0 index
    movq    (%r14,%rax,8), %rax
    vmovq   %rax, %xmm5               # xmm5[0] = sorted[mid0]

    vpextrd $1, %xmm4, %eax           # lane 1 index
    movq    (%r14,%rax,8), %rax
    vmovq   %rax, %xmm6
    vinserti128 $1, %xmm6, %xmm5, %ymm5  # ymm5[0:1] = sorted[mid0..1]

    vpextrd $2, %xmm4, %eax           # lane 2 index
    movq    (%r14,%rax,8), %rax
    vmovq   %rax, %xmm6
    vinserti128 $0, %xmm6, %ymm5, %ymm5  # ymm5[2] = sorted[mid2]

    vpextrd $3, %xmm4, %eax           # lane 3 index
    movq    (%r14,%rax,8), %rax
    vmovq   %rax, %xmm6
    vinserti128 $1, %xmm6, %ymm5, %ymm5  # ymm5[3] = sorted[mid3]
    /* ymm5 now holds sorted[mid] for 4 lanes */

    /* cmp = (sorted[mid] < key)  ->  key > sorted[mid] */
    vpcmpgtq %ymm5, %ymm0, %ymm6      # ymm6 = cmp mask

    /* low = blendv(low, mid+1, cmp) for active lanes */
    vpaddd  $1, %ymm4, %ymm7          # ymm7 = mid + 1
    vpblendvdd %ymm6, %ymm1, %ymm7, %ymm1  # ymm1 = new low

    /* high = blendv(high, mid, ~cmp) for active lanes.
     * Compute ~cmp & active mask.
     */
    vpcmpeqd %ymm3, %ymm3, %ymm7      # ymm7 = all-ones
    vpxor   %ymm6, %ymm7, %ymm7       # ymm7 = ~cmp
    vpand   %ymm3, %ymm7, %ymm7       # ymm7 = ~cmp & active
    vpblendvdd %ymm7, %ymm2, %ymm4, %ymm2  # ymm2 = new high

    jmp     .Lvec_binsearch

.Lvec_store:
    /* Result is in ymm1 (low). Store 4 x 64-bit indices. */
    vmovdqu %ymm1, (%r11)
    addq    $32, %r11
    decq    %rax
    jnz     .Lvec_loop

    /*------------------------------------------------------------
     * Scalar cleanup for remaining queries (q % 4).
     *------------------------------------------------------------*/
.Lscalar_loop:
    movq    %r13, %rcx
    andq    $3, %rcx
    jz      .Ldone

.Lscalar_one:
    movq    (%r12), %rdi        # key
    addq    $8, %r12

    xorl    %eax, %eax          # low = 0
    movq    %r15, %rdx          # high = n

    .align 4
.Lbinsearch:
    cmpq    %rdx, %rax
    jge     .Lfound             # low >= high

    leaq    (%rax,%rdx), %rsi
    shrq    %rsi                # mid = (low + high) / 2
    movq    (%r14,%rsi,8), %rbx # sorted[mid]

    cmpq    %rbx, %rdi
    cmovg   %rsi, %rax          # if (key > sorted[mid]) low = mid + 1
    leaq    1(%rsi), %rsi
    cmovg   %rsi, %rax
    cmovle  %rsi, %rdx          # else high = mid
    jmp     .Lbinsearch

.Lfound:
    movq    %rax, (%r11)
    addq    $8, %r11
    decq    %rcx
    jnz     .Lscalar_one

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size lower_bound, .-lower_bound
