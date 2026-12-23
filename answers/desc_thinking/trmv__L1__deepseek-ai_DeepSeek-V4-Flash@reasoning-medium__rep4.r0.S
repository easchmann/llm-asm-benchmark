/* trmv: y[i] = sum_{j=0..i} L[i*n+j] * x[j]  (row-major lower triangular) */
    .text
    .globl trmv
    .type trmv, @function

trmv:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r8          /* n */
    mov %rsi, %r9          /* L */
    mov %rdx, %r10         /* x */
    mov %rcx, %r11         /* y */

    xor %r12, %r12         /* i = 0 */
    xor %r13, %r13         /* offset = i * n (in elements) */

.Lrow_loop:
    cmp %r8, %r12
    jge .Ldone

    /* row_ptr = L + offset * 8 */
    lea (%r9, %r13, 8), %r14

    /* count = i + 1 */
    mov %r12, %rax
    inc %rax

    /* number of full vector groups of 4 = count / 4 */
    mov %rax, %rdx
    shr $2, %rdx
    test %rdx, %rdx
    jz .Lscalar_row

    /* vector part: accumulate 4 doubles at a time */
    vxorpd %ymm0, %ymm0, %ymm0    /* acc = 0 */
    xor %rbx, %rbx                /* j = 0 */
    mov %rdx, %r15                /* loop counter */

.Lvector_loop:
    vmovupd (%r14, %rbx, 8), %ymm1   /* L[i][j..j+3] */
    vmovupd (%r10, %rbx, 8), %ymm2   /* x[j..j+3] */
    vmulpd %ymm2, %ymm1, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    add $4, %rbx
    dec %r15
    jnz .Lvector_loop

    /* horizontal sum of ymm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    /* tail: count % 4 */
    mov %rax, %rcx
    and $3, %rcx
    jz .Lstore_result

.Ltail_loop:
    vmovsd (%r14, %rbx, 8), %xmm1
    vmulsd (%r10, %rbx, 8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc %rbx
    dec %rcx
    jnz .Ltail_loop

    jmp .Lstore_result

.Lscalar_row:
    /* pure scalar for count < 4 */
    vxorpd %xmm0, %xmm0, %xmm0
    xor %rbx, %rbx
    mov %rax, %rcx

.Lscalar_loop:
    vmovsd (%r14, %rbx, 8), %xmm1
    vmulsd (%r10, %rbx, 8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc %rbx
    dec %rcx
    jnz .Lscalar_loop

.Lstore_result:
    vmovsd %xmm0, (%r11, %r12, 8)   /* y[i] = sum */

    inc %r12
    add %r8, %r13
    jmp .Lrow_loop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
