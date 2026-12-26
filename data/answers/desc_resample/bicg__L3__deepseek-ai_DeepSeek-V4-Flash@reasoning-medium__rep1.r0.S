/* bicg.S - x86-64 assembly implementation of bicg
   Computes s = A^T * r and q = A * p.
   A is n x m row-major.
*/
.globl bicg
.type bicg, @function
.text

bicg:
    /* Save callee-saved registers */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Load arguments into callee-saved and scratch registers
       rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, r on stack at 56(%rsp) */
    movq %rdi, %r12          /* m */
    movq %rsi, %r13          /* n */
    movq %rdx, %r14          /* A */
    movq %rcx, %r15          /* s */
    movq %r8, %rbx           /* q */
    movq %r9, %rbp           /* p */
    movq 56(%rsp), %r8       /* r */

    /* -------------------- Initialize s to zero -------------------- */
    vxorpd %ymm0, %ymm0, %ymm0   /* zero */
    movq %r12, %rcx               /* m */
    xorl %eax, %eax               /* i = 0 */
init_s_loop:
    cmpq %rcx, %rax               /* i < m ? */
    jae init_s_done
    leaq 4(%rax), %rdx
    cmpq %rcx, %rdx
    ja init_s_scalar
    vmovupd %ymm0, (%r15,%rax,8)
    addq $4, %rax
    jmp init_s_loop
init_s_scalar:
    movsd %xmm0, (%r15,%rax,8)
    incq %rax
    jmp init_s_loop
init_s_done:

    /* -------------------- Compute s = A^T * r -------------------- */
    xorq %r9, %r9               /* j = 0 */
s_outer:
    cmpq %r13, %r9               /* j < n ? */
    jae s_outer_done

    /* load r[j] and broadcast */
    vmovsd (%r8,%r9,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    /* row_ptr = A + j*m */
    movq %r12, %rax
    imulq %r9, %rax
    addq %r14, %rax

    xorl %ecx, %ecx               /* i = 0 */
s_inner:
    cmpq %r12, %rcx
    jae s_inner_done
    leaq 4(%rcx), %rdx
    cmpq %r12, %rdx
    ja s_inner_tail

    /* vector update: s[i:i+3] += row[i:i+3] * r[j] */
    vmovupd (%rax,%rcx,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd (%r15,%rcx,8), %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r15,%rcx,8)

    addq $4, %rcx
    jmp s_inner

s_inner_tail:
    /* scalar tail */
    movsd %xmm1, %xmm2           /* r[j] */
s_tail_loop:
    cmpq %r12, %rcx
    jae s_inner_done
    movsd (%rax,%rcx,8), %xmm3
    mulsd %xmm2, %xmm3
    addsd (%r15,%rcx,8), %xmm3
    movsd %xmm3, (%r15,%rcx,8)
    incq %rcx
    jmp s_tail_loop

s_inner_done:
    incq %r9
    jmp s_outer
s_outer_done:

    /* -------------------- Compute q = A * p -------------------- */
    xorq %r9, %r9               /* j = 0 */
q_outer:
    cmpq %r13, %r9
    jae q_outer_done

    /* row_ptr = A + j*m */
    movq %r12, %rax
    imulq %r9, %rax
    addq %r14, %rax

    /* accumulators */
    vxorpd %ymm0, %ymm0, %ymm0  /* vector acc */
    vxorpd %xmm4, %xmm4, %xmm4  /* scalar tail acc */

    xorl %ecx, %ecx             /* i = 0 */
q_inner:
    cmpq %r12, %rcx
    jae q_inner_done
    leaq 4(%rcx), %rdx
    cmpq %r12, %rdx
    ja q_inner_tail

    /* vector dot product accumulate */
    vmovupd (%rax,%rcx,8), %ymm1
    vmovupd (%rbp,%rcx,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $4, %rcx
    jmp q_inner

q_inner_tail:
    /* scalar tail accumulate */
q_tail_loop:
    cmpq %r12, %rcx
    jae q_inner_done
    movsd (%rax,%rcx,8), %xmm1
    mulsd (%rbp,%rcx,8), %xmm1
    addsd %xmm1, %xmm4
    incq %rcx
    jmp q_tail_loop

q_inner_done:
    /* reduce vector accumulator ymm0 to scalar */
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddpd %ymm0, %ymm1, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vmovsd %xmm0, %xmm5
    /* add scalar tail sum */
    vaddsd %xmm4, %xmm5, %xmm5
    /* store q[j] */
    movsd %xmm5, (%rbx,%r9,8)

    incq %r9
    jmp q_outer
q_outer_done:

    /* clear upper YMM state */
    vzeroupper

    /* restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size bicg, .-bicg
.section .note.GNU-stack,"",@progbits
