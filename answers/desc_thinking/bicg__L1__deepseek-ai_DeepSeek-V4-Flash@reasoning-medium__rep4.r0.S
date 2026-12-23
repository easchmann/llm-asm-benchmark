/*
 * bicg: compute s and q based on matrix A, vectors p, r.
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 */
    .text
    .globl bicg
    .type bicg, @function
bicg:
    /* Load r from stack (7th argument) before pushing registers */
    movq 8(%rsp), %rdx          /* r -> %rdx */

    /* Preserve callee-saved registers */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Copy arguments to callee-saved registers */
    movq %rdi, %r12             /* m */
    movq %rsi, %r13             /* n */
    movq %rdx, %r14             /* A */
    movq %rcx, %r15             /* s */
    movq %r8,  %rbx             /* q */
    movq %r9,  %rbp             /* p */
    /* %rdx already contains r */

    /* Zero s: set m*8 bytes to 0 using rep stosq */
    cld
    xorl %eax, %eax               /* rax = 0 */
    movq %r12, %rcx               /* count = m */
    movq %r15, %rdi               /* dest = s */
    rep stosq                     /* store 0 in each 8-byte word */

    /* Initialize outer loop pointers */
    movq %r14, %r11               /* row_ptr = A */
    movq %rdx, %rdi               /* r_ptr = r (current r element) */
    movq %rbx, %r8                /* q_ptr = q (current q element) */
    xorl %esi, %esi               /* i = 0 */

.Lrow_loop:
    cmpq %r13, %rsi               /* if (i >= n) break */
    jae .Ldone

    /* Broadcast r[i] to all lanes of ymm1 */
    vbroadcastsd (%rdi), %ymm1    /* ymm1 = [r[i], r[i], r[i], r[i]] */
    vmovsd (%rdi), %xmm5          /* xmm5 = r[i] (scalar for tail) */

    /* Vector accumulator for dot product */
    vxorpd %ymm2, %ymm2, %ymm2    /* ymm2 = 0 */
    /* Scalar accumulator for tail elements */
    vxorpd %xmm4, %xmm4, %xmm4    /* xmm4 = 0 */

    /* Inner loop over columns */
    xorl %r9d, %r9d               /* j = 0 */
    movq %r12, %r10
    subq $4, %r10                 /* r10 = m - 4, if m<4 then r10<0 */
    cmpq %r9, %r10
    jb  .Ltail                    /* if j > m-4 skip vector loop */

.Lvector:
    /* Load A[row][j..j+3] and p[j..j+3] */
    vmovupd (%r11, %r9, 8), %ymm3 /* ymm3 = A */
    vmovupd (%rbp, %r9, 8), %ymm0 /* ymm0 = p */
    vmulpd  %ymm0, %ymm3, %ymm0   /* ymm0 = A * p */
    vaddpd  %ymm0, %ymm2, %ymm2   /* acc += A*p */

    /* Update s[j..j+3] += r[i] * A[j..j+3] */
    vmulpd  %ymm1, %ymm3, %ymm6   /* ymm6 = r[i] * A */
    vmovupd (%r15, %r9, 8), %ymm7 /* ymm7 = s[j..j+3] */
    vaddpd  %ymm6, %ymm7, %ymm7   /* s += r*A */
    vmovupd %ymm7, (%r15, %r9, 8) /* store s */

    addq $4, %r9
    cmpq %r10, %r9
    jle .Lvector

.Ltail:
    cmpq %r12, %r9
    jge .Lrow_end                 /* if j >= m, row done */

.Lscalar:
    /* q contribution: A[j] * p[j] */
    movsd (%r11, %r9, 8), %xmm0   /* xmm0 = A[j] */
    movsd (%rbp, %r9, 8), %xmm3   /* xmm3 = p[j] */
    mulsd %xmm3, %xmm0            /* xmm0 = A[j]*p[j] */
    addsd %xmm0, %xmm4            /* sum_tail += A[j]*p[j] */

    /* s[j] += r[i] * A[j] */
    movsd (%r11, %r9, 8), %xmm0   /* xmm0 = A[j] */
    mulsd %xmm5, %xmm0            /* xmm0 = r[i]*A[j] */
    movsd (%r15, %r9, 8), %xmm6   /* xmm6 = s[j] */
    addsd %xmm0, %xmm6
    movsd %xmm6, (%r15, %r9, 8)   /* store s[j] */

    incq %r9
    cmpq %r12, %r9
    jl .Lscalar

.Lrow_end:
    /* Combine vector accumulator (ymm2) and scalar tail sum (xmm4) */
    vextractf128 $1, %ymm2, %xmm1 /* xmm1 = high lane of ymm2 */
    vaddpd %xmm1, %xmm2, %xmm0    /* xmm0 = [A0+A2, A1+A3] */
    movhlps %xmm0, %xmm1          /* xmm1 low = high of xmm0 */
    addsd %xmm1, %xmm0            /* xmm0 low = sum of the pair */
    addsd %xmm4, %xmm0            /* add scalar tail sum */
    movsd %xmm0, (%r8)            /* q[i] = total sum */

    /* Advance pointers and counter */
    movq %r12, %rax
    shlq $3, %rax                 /* rax = m*8 */
    addq %rax, %r11               /* row_ptr += m*8 */
    addq $8, %rdi                 /* r_ptr++ */
    addq $8, %r8                  /* q_ptr++ */
    incq %rsi                     /* i++ */
    jmp .Lrow_loop

.Ldone:
    /* Restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size bicg, .-bicg
