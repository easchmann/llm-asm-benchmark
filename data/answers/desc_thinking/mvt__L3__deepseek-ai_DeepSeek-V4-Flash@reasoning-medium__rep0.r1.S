.section .text
.globl mvt
.type mvt, @function
mvt:
    /* Save callee-saved registers */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Save arguments in callee-saved registers */
    movq %rdi, %r12      /* n */
    movq %rsi, %r13      /* x1 */
    movq %rdx, %r14      /* x2 */
    movq %rcx, %r15      /* y1 */
    movq %r8, %rbx       /* y2 */
    movq %r9, %rbp       /* A */

    /* i = 0 */
    xorq %rdi, %rdi

.Louter:
    /* while (i < n) */
    cmpq %r12, %rdi
    jge .Lend_outer

    /* r9 = &A[i * n] */
    movq %rdi, %rax
    imulq %r12, %rax
    leaq (%rbp,%rax,8), %r9

    /* r11 = &y2[i] */
    leaq (%rbx,%rdi,8), %r11

    /* sum = 0 (scalar) */
    xorpd %xmm0, %xmm0

    /* vector sum = 0 */
    vxorpd %ymm0, %ymm0, %ymm0

    /* j = 0 */
    xorq %rsi, %rsi

    /* if n >= 4, run vector loop */
    movq %r12, %r10
    subq $4, %r10
    jl .Ltail

.Lvector:
    /* while (j <= n-4) */
    cmpq %r10, %rsi
    jg .Lvector_done

    /* Load 4 A elements */
    vmovupd (%r9,%rsi,8), %ymm1
    /* Load 4 y1 elements */
    vmovupd (%r15,%rsi,8), %ymm2
    /* ymm2 = A * y1 */
    vmulpd %ymm1, %ymm2, %ymm2
    /* accumulate sum_vec */
    vaddpd %ymm2, %ymm0, %ymm0

    /* Update x2: x2[j..j+3] += A * y2[i] */
    vmovupd (%r14,%rsi,8), %ymm3
    vbroadcastsd (%r11), %ymm4   /* broadcast y2[i] */
    vmulpd %ymm1, %ymm4, %ymm5
    vaddpd %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%r14,%rsi,8)

    addq $4, %rsi
    jmp .Lvector

.Lvector_done:
    /* Reduce ymm0 (4 doubles) to xmm0 (scalar) */
    subq $32, %rsp
    vmovupd %ymm0, (%rsp)
    movsd (%rsp), %xmm0
    addsd 8(%rsp), %xmm0
    addsd 16(%rsp), %xmm0
    addsd 24(%rsp), %xmm0
    addq $32, %rsp

.Ltail:
    /* Handle remaining j (0 to n-1) */
    cmpq %r12, %rsi
    jge .Ltail_done

.Ltail_loop:
    /* a = A[i*n + j] */
    movsd (%r9,%rsi,8), %xmm1

    /* sum += a * y1[j] */
    movsd (%r15,%rsi,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    /* x2[j] += a * y2[i] */
    movsd (%r14,%rsi,8), %xmm3
    movsd (%r11), %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, (%r14,%rsi,8)

    incq %rsi
    cmpq %r12, %rsi
    jl .Ltail_loop

.Ltail_done:
    /* x1[i] += sum */
    movsd (%r13,%rdi,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r13,%rdi,8)

    incq %rdi
    jmp .Louter

.Lend_outer:
    /* Restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
