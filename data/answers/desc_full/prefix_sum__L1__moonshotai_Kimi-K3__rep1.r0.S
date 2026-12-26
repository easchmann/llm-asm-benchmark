/* prefix_sum — prefix (inclusive) sum of an array of 64-bit signed integers.
 *
 * void prefix_sum(long n, const long *a, long *out)
 *
 * System V AMD64 ABI:
 *   rdi = n
 *   rsi = a
 *   rdx = out
 *
 * Strategy:
 *   - Process 4 elements per iteration with AVX2: scan within the
 *     256-bit vector, add the broadcast carry from the previous block,
 *     store, and broadcast the new last element as the next carry.
 *   - Handle the remaining 0-3 elements with a scalar loop.
 *   Only caller-saved registers are used.
 */

    .text
    .p2align 4
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    mov     %rdi, %rcx
    and     $-4, %rcx              /* rcx = n rounded down to multiple of 4  */
    xor     %eax, %eax             /* rax = i = 0                            */
    vpxor   %xmm0, %xmm0, %xmm0    /* ymm0 = running carry (broadcast) = 0   */

    test    %rcx, %rcx
    je      .Ltail

    .p2align 4
.Lvec_loop:
    vmovdqu   (%rsi,%rax,8), %ymm1        /* x = a[i..i+3]                    */
    vpslldq   $8, %ymm1, %ymm2            /* [ 0, x0,  0, x2 ]                */
    vpaddq    %ymm2, %ymm1, %ymm1         /* [ p0, p1, x2, x2+x3 ]            */
    vperm2i128 $0x08, %ymm1, %ymm1, %ymm2 /* [ 0,  0, p0, p1 ]                */
    vpshufd   $0xEE, %ymm2, %ymm2         /* [ 0,  0, p1, p1 ]                */
    vpaddq    %ymm2, %ymm1, %ymm1         /* [ p0, p1, p2, p3 ]               */
    vpaddq    %ymm0, %ymm1, %ymm1         /* add carry from previous block    */
    vmovdqu   %ymm1, (%rdx,%rax,8)        /* out[i..i+3]                      */
    vpermq    $0xFF, %ymm1, %ymm0         /* new carry = last prefix (bcast)  */
    add       $4, %rax
    cmp       %rcx, %rax
    jb        .Lvec_loop

.Ltail:
    vmovq     %xmm0, %r8           /* r8 = s = running sum                   */

    .p2align 4
.Lscalar_loop:
    cmp     %rdi, %rax
    jae     .Ldone
    add     (%rsi,%rax,8), %r8     /* s += a[i]                              */
    mov     %r8, (%rdx,%rax,8)     /* out[i] = s                             */
    inc     %rax
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
