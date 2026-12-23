/* bicg: BiCG kernel */
/* void bicg(long m, long n, const double *A, double *s, double *q,
             const double *p, const double *r); */
/* A is n x m row-major: element (i,j) = A[i*m + j] */
/* s and p have m elements, q and r have n elements */

    .text
    .globl  bicg
    .type   bicg, @function

bicg:
    /* Save callee-saved registers (r12 and r13) */
    pushq   %r12
    pushq   %r13

    /* Load arguments into stable registers */
    movq    %rdi, %r12          /* r12 = m */
    movq    %rsi, %r13          /* r13 = n */
    movq    %rdx, %rdi          /* rdi = A */
    movq    %rcx, %rsi          /* rsi = s */
    /* r8 = q, r9 = p already in place */
    /* r pointer is at original stack offset 8, now at 24(%rsp) after two pushes */
    movq    24(%rsp), %r10      /* r10 = r */

    /* Zero out s (size m doubles) */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r12, %r11
    andq    $-4, %r11           /* vector count = m - (m%4) */
    xorl    %ecx, %ecx
.Lzero_vec:
    testq   %r11, %r11
    je      .Lzero_rem
    vmovupd %ymm0, (%rsi,%rcx,8)
    addq    $4, %rcx
    subq    $4, %r11
    jmp     .Lzero_vec

.Lzero_rem:
    movq    %r12, %r11
    andq    $3, %r11            /* remainder = m%4 */
.Lzero_rem_loop:
    testq   %r11, %r11
    je      .Lzero_done
    movsd   %xmm0, (%rsi,%rcx,8)
    incq    %rcx
    decq    %r11
    jmp     .Lzero_rem_loop
.Lzero_done:

    /* Main row loop */
    xorl    %eax, %eax          /* i = 0 */
.Lrow_loop:
    testq   %r13, %r13
    je      .Ldone

    /* Load r_i = r[i], save scalar, broadcast into ymm3 */
    movsd   (%r10,%rax,8), %xmm0
    movapd  %xmm0, %xmm7        /* scalar r_i for remainder */
    vbroadcastsd %xmm0, %ymm3

    /* Initialize vector sum to zero */
    vxorpd  %ymm2, %ymm2, %ymm2

    /* Vector inner loop over j in steps of 4 */
    movq    %r12, %r11
    andq    $-4, %r11           /* number of vector iterations */
    xorl    %ecx, %ecx          /* j = 0 */
.Lcol_vec:
    testq   %r11, %r11
    je      .Lcol_rem

    /* Load A[j..j+3] and p[j..j+3] */
    vmovupd (%rdi,%rcx,8), %ymm0    /* A */
    vmovupd (%r9,%rcx,8), %ymm1     /* p */
    vmulpd  %ymm0, %ymm1, %ymm1     /* A * p */
    vaddpd  %ymm1, %ymm2, %ymm2     /* sum += A * p */

    /* Update s[j..j+3] */
    vmovupd (%rsi,%rcx,8), %ymm4    /* current s */
    vmulpd  %ymm3, %ymm0, %ymm5     /* r_i * A */
    vaddpd  %ymm5, %ymm4, %ymm4     /* s += r_i * A */
    vmovupd %ymm4, (%rsi,%rcx,8)

    addq    $4, %rcx
    subq    $4, %r11
    jmp     .Lcol_vec

    /* Reduce vector sum to scalar and handle remainder */
.Lcol_rem:
    /* Horizontal add: xmm2[0] = sum of all elements in ymm2 */
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    movsd   %xmm2, %xmm6        /* scalar sum */

    /* Remainder loop over j = (m - m%4) .. m-1 */
    movq    %r12, %r11
    andq    $3, %r11
.Lcol_rem_loop:
    testq   %r11, %r11
    je      .Lcol_done

    movsd   (%rdi,%rcx,8), %xmm0    /* a = A[j] */
    movsd   (%r9,%rcx,8), %xmm1     /* p_j */
    mulsd   %xmm0, %xmm1            /* a * p_j */
    addsd   %xmm1, %xmm6            /* sum += a * p_j */

    /* s[j] += r_i * a */
    movsd   (%rsi,%rcx,8), %xmm4
    mulsd   %xmm7, %xmm0            /* r_i * a */
    addsd   %xmm0, %xmm4
    movsd   %xmm4, (%rsi,%rcx,8)

    incq    %rcx
    decq    %r11
    jmp     .Lcol_rem_loop

.Lcol_done:
    /* Store q[i] = sum */
    movsd   %xmm6, (%r8,%rax,8)

    /* Move to next row: A += m * 8 */
    movq    %r12, %r11
    shlq    $3, %r11
    addq    %r11, %rdi

    incq    %rax
    decq    %r13
    jmp     .Lrow_loop

.Ldone:
    /* Restore callee-saved registers and return */
    popq    %r13
    popq    %r12
    ret

    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
