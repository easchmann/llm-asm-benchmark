/* x86-64 assembly implementation of prefix_sum
   using AVX2 for 8-element vector chunks and scalar tail.
   AT&T syntax, GNU assembler, System V calling convention. */

    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    /* rdi = n, rsi = a, rdx = out */
    xor %eax, %eax            /* sum = 0 */
    mov %rdi, %rcx            /* n */
    test %rcx, %rcx
    jle .Ldone                /* if n <= 0, return (n >= 1 per spec) */

    cmp $8, %rcx
    jl .Lscalar_tail          /* if n < 8, do scalar only */

    /* Vector loop: process 8 elements per iteration */
    mov %rcx, %r11            /* r11 = n (saved) */
    shr $3, %r11              /* r11 = number of 8-element chunks */
    xor %r10, %r10            /* processed element count */

.Lvec_loop:
    vmovdqu (%rsi), %ymm0     /* load 8 longs */
    /* broadcast current sum to all lanes */
    vmovq %rax, %xmm1
    vpbroadcastq %xmm1, %ymm1 /* ymm1 = sum, broadcast */

    vpaddq %ymm1, %ymm0, %ymm2 /* add offset -> prefix sum chunk */
    vmovdqu %ymm2, (%rdx)     /* store chunk to out */

    /* compute sum of the original loaded 8 elements */
    vextracti128 $1, %ymm0, %xmm3
    vpaddq %xmm3, %xmm0, %xmm4   /* pairwise sums (4 total) */
    vpshufd $0x4e, %xmm4, %xmm5
    vpaddq %xmm5, %xmm4, %xmm6   /* two sums */
    vpshufd $0xb1, %xmm6, %xmm7
    vpaddq %xmm7, %xmm6, %xmm6   /* all lanes = total sum */
    vmovq %xmm6, %r8
    add %r8, %rax               /* update running total */

    /* advance pointers */
    add $64, %rsi               /* 8 * 8 bytes */
    add $64, %rdx
    add $8, %r10
    dec %r11
    jnz .Lvec_loop

    /* remaining elements after the vector loop */
    mov %rcx, %r8
    sub %r10, %r8               /* remaining count */
    test %r8, %r8
    jz .Ldone

    /* scalar tail (rsi and rdx already point to next item) */
    mov %r8, %rcx
.Lscalar_tail:
    mov (%rsi), %r8
    add %r8, %rax
    mov %rax, (%rdx)
    add $8, %rsi
    add $8, %rdx
    dec %rcx
    jnz .Lscalar_tail

.Ldone:
    vzeroupper                  /* clean upper YMM state */
    ret
    .size prefix_sum, .-prefix_sum
