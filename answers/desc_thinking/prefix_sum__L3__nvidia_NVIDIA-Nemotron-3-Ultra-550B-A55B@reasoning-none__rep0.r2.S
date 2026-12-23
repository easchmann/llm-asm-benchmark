.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    /* Arguments: rdi=n, rsi=a, rdx=out */
    test %rdi, %rdi
    jle .Lend

    /* Align the start of 'a' for vector loads (32-byte boundary) */
    mov %rsi, %rax
    and $31, %rax
    shr $3, %rax         /* offset in elements (0-3) */
    test %rax, %rax
    jz .Laligned_start

    /* Scalar loop to align 'a' to 32-byte boundary */
    xor %rcx, %rcx
    xor %r8, %r8         /* running sum = 0 */
.Lscalar_align:
    add (%rsi,%rcx,8), %r8
    mov %r8, (%rdx,%rcx,8)
    inc %rcx
    cmp %rax, %rcx
    jne .Lscalar_align

    sub %rax, %rdi       /* n -= offset */
    add %rax, %rsi
    add %rax, %rdx
    test %rdi, %rdi
    jg .Laligned_start
    jmp .Lend

.Laligned_start:
    /* Main vector loop: process 4 elements per iteration */
    test %rdi, %rdi
    jle .Lscalar_cleanup

    vxorpd %ymm0, %ymm0, %ymm0   /* running sum = 0 */
    xor %rcx, %rcx               /* index */

.Lvector_loop:
    cmp %rdi, %rcx
    jge .Lvector_done

    vmovdqa (%rsi,%rcx,8), %ymm1        /* load 4 elements */
    vpaddq %ymm0, %ymm1, %ymm1          /* add running sum to each lane */
    vmovdqa %ymm1, (%rdx,%rcx,8)        /* store prefix sums */

    /* Extract last element of ymm1 to update running sum for next iteration */
    vextracti128 $1, %ymm1, %xmm2       /* get high 128 bits */
    vpextrq $1, %xmm2, %rax             /* get 4th element (index 3) */
    vmovq %rax, %xmm0
    vpbroadcastq %xmm0, %ymm0           /* broadcast last sum to all lanes */

    add $4, %rcx
    jmp .Lvector_loop

.Lvector_done:
    sub %rcx, %rdi           /* remaining elements */
    lea (%rsi,%rcx,8), %rsi  /* advance a */
    lea (%rdx,%rcx,8), %rdx  /* advance out */

.Lscalar_cleanup:
    test %rdi, %rdi
    jle .Lend

    /* running sum starts from last element written */
    mov -8(%rdx), %r8
.Lscalar_loop:
    add (%rsi), %r8
    mov %r8, (%rdx)
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jne .Lscalar_loop

.Lend:
    ret
.size prefix_sum, .-prefix_sum
