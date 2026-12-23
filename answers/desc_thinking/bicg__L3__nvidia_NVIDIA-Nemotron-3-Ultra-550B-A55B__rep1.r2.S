.section .text
.global bicg
.type bicg, @function
.align 16

bicg:
    /* Load 7th argument (r) before pushing callee-saved registers */
    mov 8(%rsp), %r10        /* r */

    /* Save callee-saved registers */
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    /* Assign arguments to callee-saved registers */
    mov %rdi, %rbx           /* m */
    mov %rsi, %rbp           /* n */
    mov %rdx, %r12           /* A */
    mov %rcx, %r13           /* s */
    mov %r8,  %r14           /* q */
    mov %r9,  %r15           /* p */

    /* Precompute constants */
    lea (,%rbx,8), %r11      /* row stride in bytes (m * 8) */
    mov %rbx, %r8
    and $-8, %r8             /* limit8 = m & -8 */
    mov %rbx, %r9
    and $-4, %r9             /* limit4 = m & -4 */

    /* Zero s array (length m) */
    mov %r13, %rdi           /* s */
    vxorpd %ymm0, %ymm0, %ymm0
    xor %rax, %rax           /* index */
.zero_loop8:
    cmp %r8, %rax
    jge .zero_loop4
    vmovupd %ymm0, (%rdi,%rax,8)
    vmovupd %ymm0, 32(%rdi,%rax,8)
    add $8, %rax
    jmp .zero_loop8
.zero_loop4:
    cmp %r9, %rax
    jge .zero_scalar
    vmovupd %ymm0, (%rdi,%rax,8)
    add $4, %rax
    jmp .zero_loop4
.zero_scalar:
    cmp %rbx, %rax
    jge .zero_done
    vmovsd %xmm0, (%rdi,%rax,8)
    inc %rax
    jmp .zero_scalar
.zero_done:

    /* Initialize row pointer */
    mov %r12, %rsi           /* current row = A */
    xor %rax, %rax           /* row index i = 0 */

.row_loop:
    cmp %rbp, %rax
    jge .row_loop_end

    /* Load r[i] and broadcast to ymm0, keep in xmm7 for scalar */
    vmovsd (%r10,%rax,8), %xmm7
    vbroadcastsd %xmm7, %ymm0

    /* Initialize q vector accumulator (ymm1) and scalar accumulator (xmm6) */
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %xmm6, %xmm6, %xmm6

    /* Column index */
    xor %rcx, %rcx

    /* Vector loop: process 8 elements per iteration */
    cmp %r8, %rcx
    jge .col_loop4

.col_loop8:
    /* First 4 elements */
    vmovupd (%rsi,%rcx,8), %ymm2          /* A1 */
    vmovupd (%r15,%rcx,8), %ymm3          /* p1 */
    vmulpd %ymm3, %ymm2, %ymm4            /* A1 * p1 */
    vaddpd %ymm4, %ymm1, %ymm1            /* accumulate q */

    /* Second 4 elements */
    vmovupd 32(%rsi,%rcx,8), %ymm5        /* A2 */
    vmovupd 32(%r15,%rcx,8), %ymm8        /* p2 */
    vmulpd %ymm8, %ymm5, %ymm9            /* A2 * p2 */
    vaddpd %ymm9, %ymm1, %ymm1            /* accumulate q */

    /* Update s for first 4 elements */
    vmulpd %ymm0, %ymm2, %ymm4            /* A1 * r_i */
    vmovupd (%r13,%rcx,8), %ymm10
    vaddpd %ymm4, %ymm10, %ymm10
    vmovupd %ymm10, (%r13,%rcx,8)

    /* Update s for second 4 elements */
    vmulpd %ymm0, %ymm5, %ymm9            /* A2 * r_i */
    vmovupd 32(%r13,%rcx,8), %ymm10
    vaddpd %ymm9, %ymm10, %ymm10
    vmovupd %ymm10, 32(%r13,%rcx,8)

    add $8, %rcx
    cmp %r8, %rcx
    jl .col_loop8

    /* Vector loop: process 4 elements per iteration */
.col_loop4:
    cmp %r9, %rcx
    jge .col_scalar

    vmovupd (%rsi,%rcx,8), %ymm2          /* A chunk */
    vmovupd (%r15,%rcx,8), %ymm3          /* p chunk */
    vmulpd %ymm3, %ymm2, %ymm4            /* A * p */
    vaddpd %ymm4, %ymm1, %ymm1            /* accumulate q */

    vmulpd %ymm0, %ymm2, %ymm4            /* A * r_i */
    vmovupd (%r13,%rcx,8), %ymm8
    vaddpd %ymm4, %ymm8, %ymm8
    vmovupd %ymm8, (%r13,%rcx,8)

    add $4, %rcx
    jmp .col_loop4

    /* Scalar loop for remainder */
.col_scalar:
    cmp %rbx, %rcx
    jge .col_done

    /* q scalar accumulation */
    movsd (%rsi,%rcx,8), %xmm2
    mulsd (%r15,%rcx,8), %xmm2
    addsd %xmm2, %xmm6

    /* s scalar update */
    movsd (%rsi,%rcx,8), %xmm2
    mulsd %xmm7, %xmm2
    addsd (%r13,%rcx,8), %xmm2
    movsd %xmm2, (%r13,%rcx,8)

    inc %rcx
    jmp .col_scalar

.col_done:
    /* Horizontal sum of ymm1 (4 doubles) */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    /* Add scalar remainder */
    addsd %xmm6, %xmm1
    /* Store q[i] */
    movsd %xmm1, (%r14,%rax,8)

    /* Advance to next row */
    inc %rax
    add %r11, %rsi
    jmp .row_loop

.row_loop_end:
    /* Restore callee-saved registers */
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size bicg, .-bicg
