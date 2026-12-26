/* syrk.S
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 *
 * C = alpha * A * A^T + beta * C, lower triangle (including diagonal) only.
 *
 * SysV AMD64 calling convention:
 *   rdi = n
 *   rsi = m
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rdx = C
 *   rcx = A
 */

    .text
    .globl syrk
    .type syrk, @function
syrk:
    /* Save callee-saved registers we will use */
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    /* Move persistent values into callee-saved registers */
    mov  %rdi, %r13      /* r13 = n */
    mov  %rsi, %r14      /* r14 = m */
    mov  %rdx, %r15      /* r15 = C */
    mov  %rcx, %rbx      /* rbx = A */
    /* xmm0 = alpha, xmm1 = beta  (kept untouched throughout) */

    xor  %r12, %r12      /* i = 0 */

.Louter_loop:
    cmp  %r13, %r12
    jge  .Ldone

    /* rowA_i = A + i*m  (element pointer) */
    mov  %r12, %rax
    imul %r14, %rax
    lea  (%rbx,%rax,8), %r9

    /* rowC_i = C + i*n  (element pointer, points at C[i][0]) */
    mov  %r12, %rax
    imul %r13, %rax
    lea  (%r15,%rax,8), %rdi

    xor  %r8, %r8         /* j = 0 */

.Linner_loop:
    cmp  %r12, %r8
    jg   .Linner_done

    /* rowA_j = A + j*m */
    mov  %r8, %rax
    imul %r14, %rax
    lea  (%rbx,%rax,8), %r10

    /* dot product of rowA_i and rowA_j over m elements */
    vxorpd %ymm4, %ymm4, %ymm4
    xor  %rcx, %rcx        /* k = 0 */
    mov  %r14, %rdx
    and  $-4, %rdx          /* vectorizable bound: m rounded down to mult of 4 */

.Lvec_loop:
    cmp  %rdx, %rcx
    jge  .Lvec_done
    vmovupd (%r9,%rcx,8), %ymm5
    vmovupd (%r10,%rcx,8), %ymm6
    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    add  $4, %rcx
    jmp  .Lvec_loop

.Lvec_done:
    /* horizontal reduce ymm4 (4 doubles) into xmm4[0] */
    vextractf128 $1, %ymm4, %xmm5
    vaddpd %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4

.Lscalar_loop:
    cmp  %r14, %rcx
    jge  .Lscalar_done
    vmovsd (%r9,%rcx,8), %xmm5
    vmovsd (%r10,%rcx,8), %xmm6
    vmulsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    inc  %rcx
    jmp  .Lscalar_loop

.Lscalar_done:
    /* C[i][j] = alpha*dot + beta*C[i][j] */
    lea  (%rdi,%r8,8), %rax
    vmulsd %xmm0, %xmm4, %xmm7   /* alpha * dot */
    vmovsd (%rax), %xmm6
    vmulsd %xmm1, %xmm6, %xmm6   /* beta * C[i][j] */
    vaddsd %xmm6, %xmm7, %xmm7
    vmovsd %xmm7, (%rax)

    inc  %r8
    jmp  .Linner_loop

.Linner_done:
    inc  %r12
    jmp  .Louter_loop

.Ldone:
    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

    .size syrk, .-syrk
