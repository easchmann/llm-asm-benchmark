.globl mvt
.text
mvt:
    push %rbx

    /* ---------------------------------------------------------
       loop 1:
       for i in 0..n-1:
           x1[i] += sum_{j=0}^{n-1} A[i*n+j] * y_1[j]
       (vectorized over j, horizontal reduction at the end)
       --------------------------------------------------------- */
    xor %rbx, %rbx              /* i = 0 */
.L1_outer:
    cmp %rdi, %rbx
    jge .L1_done

    mov %rbx, %rax
    imul %rdi, %rax             /* rax = i * n */
    lea (%r9,%rax,8), %r10      /* r10 = &A[i*n]  (row pointer) */
    mov %rcx, %r11               /* r11 = &y_1[0] */
    mov %rdi, %rax               /* rax = remaining j count = n */
    vxorpd %ymm0, %ymm0, %ymm0

.L1_inner_vec:
    cmp $4, %rax
    jl .L1_inner_tail
    vmovupd (%r10), %ymm1
    vmovupd (%r11), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $32, %r10
    add $32, %r11
    sub $4, %rax
    jmp .L1_inner_vec

.L1_inner_tail:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.L1_scalar_loop:
    test %rax, %rax
    jz .L1_store
    vmovsd (%r10), %xmm1
    vmovsd (%r11), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add $8, %r10
    add $8, %r11
    dec %rax
    jmp .L1_scalar_loop

.L1_store:
    vmovsd (%rsi,%rbx,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi,%rbx,8)
    inc %rbx
    jmp .L1_outer
.L1_done:

    /* ---------------------------------------------------------
       loop 2:
       for i in 0..n-1:
           x2[i] += sum_{j=0}^{n-1} A[j*n+i] * y_2[j]
       Implemented by processing 4 values of i at a time
       (loop interchange: outer over i-blocks, inner over j).
       For a fixed i this still sums over j in increasing order,
       so results match the reference summation order exactly.
       --------------------------------------------------------- */
    xor %rbx, %rbx              /* i = 0 */
.L2_outer:
    mov %rdi, %rax
    sub %rbx, %rax              /* rax = n - i (remaining) */
    cmp $4, %rax
    jl .L2_tail

    vxorpd %ymm0, %ymm0, %ymm0
    lea (%r9,%rbx,8), %r10      /* r10 = &A[0*n + i] */
    mov %r8, %r11                /* r11 = &y_2[0] */
    mov %rdi, %rax               /* rax = remaining j count = n */

.L2_inner:
    test %rax, %rax
    jz .L2_inner_done
    vmovupd (%r10), %ymm1
    vmovsd (%r11), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    mov %rdi, %rcx
    shl $3, %rcx
    add %rcx, %r10               /* advance to next row: + n*8 */
    add $8, %r11
    dec %rax
    jmp .L2_inner

.L2_inner_done:
    vmovupd (%rdx,%rbx,8), %ymm1
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rbx,8)
    add $4, %rbx
    jmp .L2_outer

.L2_tail:
    cmp %rdi, %rbx
    jge .L2_done

    vxorpd %xmm0, %xmm0, %xmm0
    lea (%r9,%rbx,8), %r10
    mov %r8, %r11
    mov %rdi, %rax

.L2_tail_inner:
    test %rax, %rax
    jz .L2_tail_store
    vmovsd (%r10), %xmm1
    vmovsd (%r11), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    mov %rdi, %rcx
    shl $3, %rcx
    add %rcx, %r10
    add $8, %r11
    dec %rax
    jmp .L2_tail_inner

.L2_tail_store:
    vmovsd (%rdx,%rbx,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rdx,%rbx,8)
    inc %rbx
    jmp .L2_tail
.L2_done:

    vzeroupper
    pop %rbx
    ret
