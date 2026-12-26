/* prefix_sum: computes out[i] = sum_{j=0..i} a[j] */
    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    /* rdi = n, rsi = a, rdx = out */
    xor    %r8, %r8              /* S = 0 (cumulative scalar sum) */
    mov    %rdi, %r9             /* remaining count */

    /* process 4 elements at a time with AVX2 */
.Lloop4:
    cmp    $4, %r9
    jl     .Ltail

    vmovdqu (%rsi), %ymm0        /* v0 = [a0, a1, a2, a3] */
    vpslldq $8, %ymm0, %ymm1     /* v1 = [0, a0, 0, a2] (per 128-bit lane) */
    vpaddq %ymm1, %ymm0, %ymm2   /* v2 = [a0, a0+a1, a2, a2+a3] */

    /* extract a0+a1 to add to the upper lane */
    vpextrq $1, %xmm2, %rax      /* rax = a0+a1 */
    vmovq  %rax, %xmm3
    vpbroadcastq %xmm3, %ymm3    /* ymm3 = [rax, rax, rax, rax] */
    vpxor  %xmm4, %xmm4, %xmm4   /* zero vector */
    vpblendd $0xF0, %ymm4, %ymm3, %ymm5 /* ymm5 = [0, 0, rax, rax] */
    vpaddq %ymm5, %ymm2, %ymm2   /* v2 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3] */

    /* extract total sum of this block (elem 3) */
    vpermq $0x03, %ymm2, %ymm3
    vmovq  %xmm3, %r11           /* r11 = total block sum */

    /* add scalar S to every element */
    vmovq  %r8, %xmm3
    vpbroadcastq %xmm3, %ymm3
    vpaddq %ymm3, %ymm2, %ymm2   /* final prefix sums for this block */
    vmovdqu %ymm2, (%rdx)

    /* update S */
    add    %r11, %r8

    /* advance pointers and counter */
    add    $32, %rsi
    add    $32, %rdx
    sub    $4, %r9
    jmp    .Lloop4

    /* handle remaining 0-3 elements with scalar code */
.Ltail:
    test   %r9, %r9
    jz     .Ldone
.Ltail_loop:
    mov    (%rsi), %rax
    add    %rax, %r8
    mov    %r8, (%rdx)
    add    $8, %rsi
    add    $8, %rdx
    dec    %r9
    jnz    .Ltail_loop

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum
