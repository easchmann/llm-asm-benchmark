/*
 * bicg: computes s = A^T r and q = A p
 * A is n x m row-major, s and p length m, q and r length n.
 * x86-64 assembly with AVX2, GNU assembler, AT&T syntax.
 */
.section .text
.balign 16
.globl bicg
.type bicg, @function
bicg:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load arguments into callee-saved registers */
    movq    %rdi, %r12          /* m */
    movq    %rsi, %r13          /* n */
    movq    %rdx, %r14          /* A */
    movq    %rcx, %r15          /* s */
    /* %r8 = q, %r9 = p */
    /* 7th argument r is on stack at 8(%rsp) before pushes, now at 48(%rsp) */
    movq    48(%rsp), %r10      /* r */

    /* Zero vector s (length m) */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rbx, %rbx
zero_s_loop:
    cmpq    %rbx, %r12
    jge     zero_s_done
    leaq    4(%rbx), %rax
    cmpq    %rax, %r12
    jl      zero_s_scalar       /* Fixed: jl instead of jg */
    vmovupd %ymm0, (%r15,%rbx,8)
    addq    $4, %rbx
    jmp     zero_s_loop
zero_s_scalar:
    movq    $0, (%r15,%rbx,8)
    incq    %rbx
    jmp     zero_s_loop
zero_s_done:

    /* Zero vector q (length n) */
    xorq    %rbx, %rbx
zero_q_loop:
    cmpq    %rbx, %r13
    jge     zero_q_done
    leaq    4(%rbx), %rax
    cmpq    %rax, %r13
    jl      zero_q_scalar       /* Fixed: jl instead of jg */
    vmovupd %ymm0, (%r8,%rbx,8)
    addq    $4, %rbx
    jmp     zero_q_loop
zero_q_scalar:
    movq    $0, (%r8,%rbx,8)
    incq    %rbx
    jmp     zero_q_loop
zero_q_done:

    /* Main loop over rows i = 0 .. n-1 */
    xorq    %r11, %r11          /* i = 0 */
row_loop:
    cmpq    %r11, %r13
    jge     row_done

    /* Load r_i and broadcast to ymm5 */
    vmovsd  (%r10,%r11,8), %xmm5
    vbroadcastsd %xmm5, %ymm5

    /* Initialize scalar accumulator for q_i (xmm6) and vector partials (ymm0) */
    vxorpd  %xmm6, %xmm6, %xmm6
    vxorpd  %ymm0, %ymm0, %ymm0

    /* Compute base address of current row of A: rowA = A + i*m*8 */
    movq    %r11, %rax
    imulq   %r12, %rax          /* rax = i*m */
    leaq    (%r14,%rax,8), %rax /* rax = rowA_base */

    /* Inner loop over columns j = 0 .. m-1 */
    xorq    %rbx, %rbx
vec_loop:
    cmpq    %rbx, %r12
    jge     vec_done
    leaq    4(%rbx), %rdx
    cmpq    %rdx, %r12
    jl      scalar_loop         /* Fixed: jl instead of jg */

    /* Load p_vec and a_vec */
    vmovupd (%r9,%rbx,8), %ymm1        /* p_vec */
    vmovupd (%rax,%rbx,8), %ymm2       /* a_vec */

    /* Accumulate q_i partials: ymm0 += p_vec * a_vec */
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    /* Accumulate s_vec: s_vec += a_vec * r_i */
    vmovupd (%r15,%rbx,8), %ymm4       /* load s_vec */
    vmulpd  %ymm2, %ymm5, %ymm3        /* a_vec * r_i */
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r15,%rbx,8)       /* store s_vec */

    addq    $4, %rbx
    jmp     vec_loop

vec_done:
    /* Horizontal sum of ymm0 partials into xmm6 */
    vextractf128 $1, %ymm0, %xmm7
    vaddpd  %xmm7, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0        /* Fixed: removed extra vhaddpd */
    vaddsd  %xmm0, %xmm6, %xmm6

scalar_loop:
    cmpq    %rbx, %r12
    jge     scalar_done

    /* Scalar multiply for q_i */
    vmovsd  (%r9,%rbx,8), %xmm1        /* p_j */
    vmovsd  (%rax,%rbx,8), %xmm2       /* A_ij */
    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm6, %xmm6

    /* Scalar update for s_j */
    vmovsd  (%r15,%rbx,8), %xmm4       /* s_j */
    vmulsd  %xmm2, %xmm5, %xmm3        /* A_ij * r_i */
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r15,%rbx,8)

    incq    %rbx
    jmp     scalar_loop

scalar_done:
    /* Store q_i */
    vmovsd  %xmm6, (%r8,%r11,8)

    incq    %r11
    jmp     row_loop

row_done:
    /* Restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size bicg, .-bicg
