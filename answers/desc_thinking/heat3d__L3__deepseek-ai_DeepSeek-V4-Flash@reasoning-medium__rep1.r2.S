/* heat3d: repeated 3D heat diffusion on n x n x n double arrays */
.section .rodata
.align 8
.LC0: .double 0.125
.LC1: .double 0.25

/* Macro: one full interior update
   Input:  r10 = source array, r11 = destination array
   Uses:   r9=n, r12=n_bytes, r13=n2_bytes, r14=n-2
   Clobbers: rax, rbx, rcx, rdx, rsi, rdi, rbp, r15, xmm0-xmm9
   Arg:    pass = 1 or 2 to generate unique labels */
.macro HEAT_PASS pass
    /* i loop (i = 1..n-2) */
    movq $1, %r15
    jmp .L\pass\()_cond_i
.L\pass\()_loop_i:
    /* src_i = r10 + i*n2_bytes */
    movq %r15, %rax
    imulq %r13, %rax
    leaq (%r10, %rax), %rcx   /* src_i */
    leaq (%r11, %rax), %rdx   /* dst_i */

    /* j loop (j = 1..n-2) */
    movq $1, %rbp
    jmp .L\pass\()_cond_j
.L\pass\()_loop_j:
    /* src_ij = src_i + j*n_bytes */
    movq %rbp, %rax
    imulq %r12, %rax
    leaq (%rcx, %rax), %rsi   /* src_ij */
    leaq (%rdx, %rax), %rdi   /* dst_ij */

    /* set p_center = src_ij + 8 (k=1) */
    leaq 8(%rsi), %rax        /* p_center */
    leaq 8(%rdi), %rbx        /* p_dst */

    /* k loop (k = 1..n-2) */
    movq $1, %rdi             /* k counter */
    jmp .L\pass\()_cond_k
.L\pass\()_loop_k:
    /* load center */
    movsd (%rax), %xmm0
    /* left */
    movsd -8(%rax), %xmm1
    /* right */
    movsd 8(%rax), %xmm2
    /* j-1 */
    movq %rax, %rsi
    subq %r12, %rsi
    movsd (%rsi), %xmm3
    /* j+1 */
    movq %rax, %rsi
    addq %r12, %rsi
    movsd (%rsi), %xmm4
    /* i-1 */
    movq %rax, %rsi
    subq %r13, %rsi
    movsd (%rsi), %xmm5
    /* i+1 */
    movq %rax, %rsi
    addq %r13, %rsi
    movsd (%rsi), %xmm6

    /* sum = left + right + j-1 + j+1 + i-1 + i+1 */
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm1

    /* val = 0.125*sum + 0.25*center */
    mulsd %xmm8, %xmm1
    mulsd %xmm9, %xmm0
    addsd %xmm0, %xmm1

    /* store to destination */
    movsd %xmm1, (%rbx)

    /* increment pointers */
    addq $8, %rax
    addq $8, %rbx

    /* increment k */
    incq %rdi
.L\pass\()_cond_k:
    cmpq %r14, %rdi
    jle .L\pass\()_loop_k

    /* increment j */
    incq %rbp
.L\pass\()_cond_j:
    cmpq %r14, %rbp
    jle .L\pass\()_loop_j

    /* increment i */
    incq %r15
.L\pass\()_cond_i:
    cmpq %r14, %r15
    jle .L\pass\()_loop_i
.endm

.text
.globl heat3d
heat3d:
    /* Save callee-saved registers */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Allocate 16 bytes to store original A and B pointers */
    subq $16, %rsp
    movq %rdx, 0(%rsp)   /* A */
    movq %rcx, 8(%rsp)   /* B */

    /* Save arguments in caller-saved registers */
    movq %rdi, %r8       /* tsteps */
    movq %rsi, %r9       /* n   */

    /* n_bytes = n * 8 */
    imulq $8, %r9, %r12
    /* n2_bytes = n * n * 8 */
    movq %r9, %rax
    imulq %rax, %rax
    shlq $3, %rax        /* multiply by 8 */
    movq %rax, %r13
    /* n_minus_2 = n - 2 */
    subq $2, %r9, %r14

    /* Load constants 0.125 and 0.25 */
    leaq .LC0(%rip), %rax
    movsd (%rax), %xmm8
    leaq .LC1(%rip), %rax
    movsd (%rax), %xmm9

    /* Check tsteps > 0 (always true by spec, but keep safe) */
    testq %r8, %r8
    jz .Ldone

.Ltstep_loop:
    /* Pass 1: B = heat(A) */
    movq 0(%rsp), %r10   /* A as source */
    movq 8(%rsp), %r11   /* B as destination */
    HEAT_PASS 1

    /* Pass 2: A = heat(B) */
    movq 8(%rsp), %r10   /* B as source */
    movq 0(%rsp), %r11   /* A as destination */
    HEAT_PASS 2

    decq %r8
    jnz .Ltstep_loop

.Ldone:
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.section .note.GNU-stack,"",@progbits
