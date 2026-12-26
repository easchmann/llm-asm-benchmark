/* prefix_sum(long n, const long *a, long *out)
 * x86-64 System V, GNU assembler, AT&T syntax.
 *
 * out[i] = a[0] + ... + a[i]  (inclusive prefix sum, 64-bit wrapping add)
 *
 * The AVX2 lane "zero-fill shift" is implemented with vpermq + vpand
 * against masks kept in ymm8/ymm9.  (vpblendq would be AVX-512 only.)
 */

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    pushq   %rbx                    /* callee-saved: block counter  */
    pushq   %r12                    /* callee-saved: tail counter   */

    movq    %rdi, %rbx
    shrq    $2, %rbx                /* rbx = B = n >> 2  (4-lane blocks) */
    movq    %rdi, %r12
    andq    $3, %r12                /* r12 = T = n & 3   (tail elements) */

    vpxor   %ymm6, %ymm6, %ymm6     /* running total in lane 3, starts 0 */
    vmovdqa .Lmask1(%rip), %ymm8    /* [ 0, ~0, ~0, ~0 ] */
    vmovdqa .Lmask2(%rip), %ymm9    /* [ 0,  0, ~0, ~0 ] */

    testq   %rbx, %rbx
    jz      .Ltail_extract

    .align  16
.Lblock:
    /* v = [v0, v1, v2, v3] */
    vmovdqu (%rsi), %ymm0

    /* layer 1: add [0, v0, v1, v2] */
    vpermq  $0x90, %ymm0, %ymm1     /* [v0, v0, v1, v2] */
    vpand   %ymm8, %ymm1, %ymm1     /* [ 0, v0, v1, v2] */
    vpaddq  %ymm1, %ymm0, %ymm2     /* [v0, v0+v1, v1+v2, v2+v3] */

    /* layer 2: add [0, 0, p1[0], p1[1]] */
    vpermq  $0x40, %ymm2, %ymm3     /* [p1[0], p1[0], p1[0], p1[1]] */
    vpand   %ymm9, %ymm3, %ymm3     /* [0, 0, p1[0], p1[1]] */
    vpaddq  %ymm3, %ymm2, %ymm4     /* within-block prefix sums */

    /* add the running total carried from the previous block */
    vpermq  $0xFF, %ymm6, %ymm5     /* broadcast lane 3 (= acc) */
    vpaddq  %ymm5, %ymm4, %ymm4     /* out[4b .. 4b+3] */

    vmovdqu %ymm4, (%rdx)           /* store; lane 3 is the new total */
    vmovdqa %ymm4, %ymm6            /* acc lives in lane 3             */

    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rbx
    jnz     .Lblock

.Ltail_extract:
    /* move the running total into %rax (0 if no block was processed) */
    vpermq  $0xFF, %ymm6, %ymm5
    vmovq   %xmm5, %rax

    testq   %r12, %r12
    jz      .Ldone

    .align  16
.Ltail:                             /* at most 3 iterations */
    movq    (%rsi), %rcx
    addq    %rcx, %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r12
    jnz     .Ltail

.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret

    .size   prefix_sum, .-prefix_sum

    .section .rodata
    .align 32
.Lmask1:
    .quad 0, -1, -1, -1
.Lmask2:
    .quad 0,  0, -1, -1

    .section .note.GNU-stack,"",@progbits
