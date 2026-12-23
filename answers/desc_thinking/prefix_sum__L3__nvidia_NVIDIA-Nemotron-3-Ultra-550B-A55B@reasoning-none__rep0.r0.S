.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    /* Arguments: rdi=n, rsi=a, rdx=out */
    test %rdi, %rdi
    jle .Lend

    /* Align the start of 'a' for vector loads */
    mov %rsi, %rax
    and $31, %rax
    shr $3, %rax         /* offset in elements */
    sub %rax, %rdi       /* n -= offset */
    test %rax, %rax
    jz .Laligned_start

    /* Scalar loop to align 'a' to 32-byte boundary */
    xor %rcx, %rcx
    mov $0, %r8
.Lscalar_align:
    add (%rsi,%rcx,8), %r8
    mov %r8, (%rdx,%rcx,8)
    inc %rcx
    cmp %rax, %rcx
    jne .Lscalar_align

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
    vpaddq %ymm0, %ymm1, %ymm1          /* add running sum */
    vmovdqa %ymm1, (%rdx,%rcx,8)        /* store prefix sums */

    /* Extract last element of ymm1 to update running sum */
    vextracti128 $1, %ymm1, %xmm2
    vpextrq $1, %xmm2, %rax
    vmovq %rax, %xmm0
    vpbroadcastq %xmm0, %ymm0           /* broadcast last sum to ymm0 */

    add $4, %rcx
    jmp .Lvector_loop

.Lvector_done:
    sub %rcx, %rdi
    lea (%rsi,%rcx,8), %rsi
    lea (%rdx,%rcx,8), %rdx

.Lscalar_cleanup:
    test %rdi, %rdi
    jle .Lend

    /* scalar running sum from last vector element */
    mov (%rdx,-8), %r8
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
