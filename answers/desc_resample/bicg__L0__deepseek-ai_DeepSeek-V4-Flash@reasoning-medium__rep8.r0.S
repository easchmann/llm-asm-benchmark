/* bicg:  void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r) */
/* x86-64, GNU assembler, AT&T syntax, System V calling convention. Uses AVX/AVX2. */

.text
.globl bicg
.type bicg, @function

bicg:
    /* Save callee-saved registers */
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    /* Move arguments to callee-saved / free caller-saved registers */
    mov %rdi, %r12          /* m */
    mov %rsi, %r13          /* n */
    mov %rdx, %rbx          /* A */
    mov %rcx, %r14          /* s */
    mov %r8,  %r15          /* q */
    mov %r9,  %rbp          /* p */
    mov 56(%rsp), %r10      /* r  (7th arg, after 6 pushes) */

    /* Zero out s[0..m-1] using AVX */
    mov %r14, %rdi          /* s ptr */
    mov %r12, %rcx          /* m */
    vxorps %ymm0, %ymm0, %ymm0

    /* Vector zero loop */
    cmp $4, %rcx
    jl .Lzero_scalar
.Lzero_vec:
    vmovupd %ymm0, (%rdi)
    add $32, %rdi
    sub $4, %rcx
    cmp $4, %rcx
    jge .Lzero_vec

    /* Scalar remainder of zero loop */
.Lzero_scalar:
    test %rcx, %rcx
    je .Lzero_done
.Lzero_tail:
    vmovsd %xmm0, (%rdi)
    add $8, %rdi
    dec %rcx
    jnz .Lzero_tail
.Lzero_done:

    /* Prepare constants for main loops */
    mov %r12, %r8           /* row_size = m * 8 */
    shl $3, %r8
    lea -4(%r12), %r9       /* limit = m-4, for vector loop condition */

    /* Outer loop over i */
    xor %r11d, %r11d        /* i = 0 */
    mov %rbx, %rdi          /* A_row_ptr = A */

.Louter_loop:
    cmp %r13, %r11
    jge .Lend

    /* address of r[i] */
    lea (%r10, %r11, 8), %rax

    /* accumulator for q[i] (vector) */
    vxorps %ymm4, %ymm4, %ymm4

    /* Set pointers for inner loop */
    mov %rbp, %rsi          /* p_ptr = p */
    mov %r14, %rcx          /* s_ptr = s */
    xor %edx, %edx          /* j = 0 */

    /* Vector inner loop (4 elements at a time) */
    cmp $4, %r12
    jl .Ltail_start

.Lvector_loop:
    cmp %r9, %rdx
    jg .Ltail_start

    vmovupd (%rdi,%rdx,8), %ymm0   /* A[i*m+j]          */
    vmovupd (%rsi,%rdx,8), %ymm1   /* p[j]              */
    vmovupd (%rcx,%rdx,8), %ymm2   /* s[j]              */
    vbroadcastsd (%rax), %ymm3     /* r[i], broadcast   */

    /* s[j] += r[i] * A[i*m+j] */
    vmulpd %ymm3, %ymm0, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx,%rdx,8)

    /* accumulate q[i] += A[i*m+j] * p[j] */
    vmulpd %ymm0, %ymm1, %ymm6
    vaddpd %ymm6, %ymm4, %ymm4

    add $4, %rdx
    jmp .Lvector_loop

.Ltail_start:
    /* reduce vector accumulator to scalar in xmm6 */
    vextractf128 $1, %ymm4, %xmm5
    vaddpd %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm6

    /* scalar remainder loop */
.Lscalar_loop:
    cmp %r12, %rdx
    jge .Lrow_done

    vmovsd (%rdi,%rdx,8), %xmm0   /* A_val */
    vmovsd (%rsi,%rdx,8), %xmm1   /* p_val */
    vmovsd (%rcx,%rdx,8), %xmm2   /* s_val */
    vmovsd (%rax), %xmm3           /* r[i]  */

    /* s[j] += r[i] * A_val */
    vmulsd %xmm3, %xmm0, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2
    vmovsd %xmm2, (%rcx,%rdx,8)

    /* acc += A_val * p_val */
    vmulsd %xmm0, %xmm1, %xmm5
    vaddsd %xmm5, %xmm6, %xmm6

    inc %rdx
    jmp .Lscalar_loop

.Lrow_done:
    /* store q[i] */
    vmovsd %xmm6, (%r15,%r11,8)

    /* advance row pointer and i */
    add %r8, %rdi
    inc %r11
    jmp .Louter_loop

.Lend:
    /* restore callee-saved registers */
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size bicg, .-bicg
