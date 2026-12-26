.section .text
.globl bicg
.type bicg, @function
bicg:
    /* Prologue: save callee-saved registers */
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    /* Load arguments into callee-saved / chosen registers */
    mov %rdi, %r12          /* r12 = m */
    mov %rsi, %r13          /* r13 = n */
    mov %rdx, %r14          /* r14 = A */
    mov %rcx, %r15          /* r15 = s */
    mov %r8, %rbx           /* rbx = q */
    mov %r9, %rbp           /* rbp = p */
    mov 56(%rsp), %r8       /* r8 = r  (7th argument) */

    /* Zero s[0..m-1] */
    xorps %xmm0, %xmm0
    xor %r9d, %r9d          /* j = 0 */
.Linit_s:
    cmp %r12, %r9
    jge .Linit_s_done
    movsd %xmm0, (%r15,%r9,8)
    inc %r9
    jmp .Linit_s
.Linit_s_done:

    /* Outer loop over rows i = 0..n-1 */
    mov %r14, %r10          /* row_ptr = A */
    xor %edi, %edi          /* i = 0 */
.Lrow_loop:
    cmp %r13, %rdi
    jge .Ldone

    /* Broadcast r[i] into ymm2 */
    vbroadcastsd (%r8,%rdi,8), %ymm2

    /* q accumulator for this row (ymm1) = 0 */
    vxorps %ymm1, %ymm1, %ymm1

    /* inner vector loop for j = 0..(m rounded down to 4)-1 */
    mov %r12, %rdx
    and $-4, %rdx           /* limit = m & ~3 */
    xor %esi, %esi          /* j = 0 */

.Linner_loop:
    cmp %rdx, %rsi
    jge .Linner_done

    /* A[j..j+3] */
    vmovupd (%r10,%rsi,8), %ymm3
    /* p[j..j+3] */
    vmovupd (%rbp,%rsi,8), %ymm4
    /* q_acc += A * p   →  ymm1 = ymm1 + ymm3*ymm4 */
    vfmadd231pd %ymm4, %ymm3, %ymm1

    /* s[j..j+3] += A[j..j+3] * r[i] */
    vmovupd (%r15,%rsi,8), %ymm5
    vfmadd231pd %ymm2, %ymm3, %ymm5
    vmovupd %ymm5, (%r15,%rsi,8)

    add $4, %rsi
    jmp .Linner_loop

.Linner_done:
    /* Horizontal sum of the four elements in ymm1 -> low scalar in xmm1 */
    vextractf128 $1, %ymm1, %xmm6
    vaddpd %xmm6, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

    /* Tail loop for remaining elements (if m not multiple of 4) */
.Ltail_loop:
    cmp %r12, %rsi
    jge .Ltail_done

    /* q[i] += A[j] * p[j] */
    movsd (%r10,%rsi,8), %xmm3
    movsd (%rbp,%rsi,8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm1

    /* s[j] += A[j] * r[i] */
    movsd (%r15,%rsi,8), %xmm5
    movsd (%r10,%rsi,8), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, (%r15,%rsi,8)

    inc %rsi
    jmp .Ltail_loop

.Ltail_done:
    /* store q[i] */
    movsd %xmm1, (%rbx,%rdi,8)

    /* advance row_ptr by m */
    add %r12, %r10
    inc %rdi
    jmp .Lrow_loop

.Ldone:
    /* Epilogue: restore callee-saved registers */
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size bicg, .-bicg
