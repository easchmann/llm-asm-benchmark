/* prefix_sum: void prefix_sum(long n, const long *a, long *out) */
.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    push %rbp
    mov %rsp, %rbp
    push %r12

    xor %r8, %r8                  /* running_sum = 0 */

    /* Number of full 4-element blocks */
    mov %rdi, %rax
    and $-4, %rax                 /* rax = n & ~3 */
    mov %rax, %r12                /* r12 = limit (multiple of 4) */
    test %r12, %r12
    jz .Lscalar                   /* if limit == 0, skip vector loop */

    vpxor %ymm2, %ymm2, %ymm2     /* zero vector for blending */
    xor %ecx, %ecx                /* i = 0 */

.Lvector_loop:
    /* Load 4 longs */
    vmovdqu (%rsi,%rcx,8), %ymm0  /* ymm0 = a[i..i+3] */

    /* Prefix sum within the 4-element block */
    vpermq $0x90, %ymm0, %ymm1    /* ymm1 = [a0, a0, a1, a2] */
    vpblendd $0x03, %ymm1, %ymm2, %ymm3  /* ymm3 = [0, a0, a1, a2] */
    vpaddq %ymm0, %ymm3, %ymm4    /* ymm4 = [a0, a0+a1, a1+a2, a2+a3] */

    vpermq $0x40, %ymm4, %ymm5    /* ymm5 = [b0, b0, b0, b1] */
    vpblendd $0x0F, %ymm5, %ymm2, %ymm5  /* ymm5 = [0, 0, b0, b1] */
    vpaddq %ymm4, %ymm5, %ymm6    /* ymm6 = prefix sum of this block */

    /* Extract total sum of this block (lane 3 of ymm6) */
    vextracti128 $1, %ymm6, %xmm1
    vpextrq $1, %xmm1, %r9        /* r9 = total of 4 elements */

    /* Add the running_sum to each element */
    vpbroadcastq %r8, %ymm7
    vpaddq %ymm7, %ymm6, %ymm6

    /* Update running_sum */
    add %r9, %r8

    /* Store the result */
    vmovdqu %ymm6, (%rdx,%rcx,8)
    add $4, %rcx
    cmp %r12, %rcx
    jl .Lvector_loop

.Lscalar:
    /* Handle remaining elements (n % 4) */
    jmp .Lscalar_cond
.Lscalar_loop:
    mov (%rsi,%rcx,8), %rax
    add %r8, %rax
    mov %rax, (%rdx,%rcx,8)
    mov %rax, %r8
    inc %rcx
.Lscalar_cond:
    cmp %rdi, %rcx
    jl .Lscalar_loop

    pop %r12
    pop %rbp
    ret
.size prefix_sum, .-prefix_sum
.section .note.GNU-stack,"",@progbits
