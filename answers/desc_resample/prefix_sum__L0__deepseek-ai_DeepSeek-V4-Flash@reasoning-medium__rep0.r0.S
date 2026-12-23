/* prefix_sum: void prefix_sum(long n, const long *a, long *out) */
    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    /* rdi = n, rsi = a, rdx = out */
    test %rdi, %rdi
    jz .Ldone

    xor %r11d, %r11d          /* s = 0 */
    cmp $4, %rdi
    jl .Lscalar_init

    mov %rdi, %r10            /* remaining elements to process */

.Lvec_loop:
    cmp $4, %r10
    jl .Lscalar_start

    /* Load 4 longs (64-bit each) into ymm0 */
    vmovdqu (%rsi), %ymm0

    /* Zero vector */
    vpxor %ymm6, %ymm6, %ymm6

    /* ---- Compute block internal prefix sums ----
       Let v = [v0, v1, v2, v3]
       We want shifted vectors:
         s1 = [0, v0, v1, v2]
         s2 = [0, 0, v0, v1]
         s3 = [0, 0, 0, v0]
       Then prefix = v + s1 + s2 + s3
    */

    /* s1 = [0, v0, v1, v2] */
    vpermq $0x90, %ymm0, %ymm1   /* [v0, v0, v1, v2] */
    vpblendd $0xFC, %ymm6, %ymm1, %ymm1  /* zero low 2 dwords -> [0, v0, v1, v2] */

    /* s2 = [0, 0, v0, v1] */
    vpermq $0x40, %ymm0, %ymm2   /* [v0, v0, v0, v1] */
    vpblendd $0xF0, %ymm6, %ymm2, %ymm2  /* zero low 4 dwords -> [0,0,v0,v1] */

    /* s3 = [0, 0, 0, v0] */
    vpermq $0x00, %ymm0, %ymm3   /* [v0, v0, v0, v0] */
    vpblendd $0xC0, %ymm6, %ymm3, %ymm3  /* zero low 6 dwords -> [0,0,0,v0] */

    /* block internal prefix sums */
    vpaddq %ymm1, %ymm0, %ymm0
    vpaddq %ymm2, %ymm0, %ymm0
    vpaddq %ymm3, %ymm0, %ymm0

    /* broadcast previous sum s (r11) to all lanes */
    vpbroadcastq %r11, %ymm7

    /* add s to whole block */
    vpaddq %ymm7, %ymm0, %ymm0

    /* store results */
    vmovdqu %ymm0, (%rdx)

    /* update s = last element (which is old_s + sum of all 4) */
    vpextrq $3, %ymm0, %r11

    /* advance pointers */
    add $32, %rsi
    add $32, %rdx
    sub $4, %r10

    jmp .Lvec_loop

.Lscalar_start:
    test %r10, %r10
    jz .Ldone

.Lscalar_loop:
    mov (%rsi), %rax
    add %rax, %r11
    mov %r11, (%rdx)
    add $8, %rsi
    add $8, %rdx
    dec %r10
    jnz .Lscalar_loop
    jmp .Ldone

.Lscalar_init:
    mov %rdi, %r10
    jmp .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size prefix_sum, .-prefix_sum
