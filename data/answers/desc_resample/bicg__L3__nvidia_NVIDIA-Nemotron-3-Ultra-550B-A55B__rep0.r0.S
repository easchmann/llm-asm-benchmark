.globl bicg
.type bicg, @function
bicg:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments (System V AMD64 ABI):
       rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r (after pushes) */
    movq    %rdi, %rbx        /* rbx = m */
    movq    %rsi, %r13        /* r13 = n */
    movq    %rdx, %r14        /* r14 = A */
    movq    %rcx, %r15        /* r15 = s */
    /* r8 = q, r9 = p already in place */
    movq    48(%rsp), %r10    /* r10 = r (7th argument, after 5 pushes = 40 bytes + 8) */

    /* Zero s array (m doubles) using rep stosq */
    movq    %rbx, %rcx        /* rcx = m */
    movq    %r15, %rdi        /* rdi = s */
    xorq    %rax, %rax
    rep stosq

    /* Precompute m*8 for row pointer increment */
    leaq    (,%rbx,8), %r12   /* r12 = m8 */

    /* row_ptr = A */
    movq    %r14, %r11        /* r11 = row_ptr */

    /* i = 0 */
    xorq    %rax, %rax

outer_loop:
    cmpq    %r13, %rax
    jge     done

    /* Load r_i = r[i] and broadcast to ymm1 */
    vmovsd  (%r10,%rax,8), %xmm1
    vpbroadcastsd %xmm1, %ymm1

    /* Zero vector dot accumulator (ymm2) and scalar remainder accumulator (xmm0) */
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %xmm0, %xmm0, %xmm0

    /* vec_end = m & ~3 (largest multiple of 4 <= m) */
    movq    %rbx, %rcx
    andq    $-4, %rcx

    /* j = 0 */
    xorq    %rdx, %rdx

vec_loop:
    cmpq    %rcx, %rdx
    jge     scalar_loop

    /* Load 4 doubles from row and p */
    vmovupd (%r11,%rdx,8), %ymm3      /* row segment */
    vmovupd (%r9,%rdx,8), %ymm4       /* p segment */

    /* Dot product: ymm4 = row * p; accumulate into ymm2 */
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    /* s update: ymm3 = row * r_i; add to s */
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd (%r15,%rdx,8), %ymm5
    vaddpd  %ymm3, %ymm5, %ymm5
    vmovupd %ymm5, (%r15,%rdx,8)

    addq    $4, %rdx
    jmp     vec_loop

scalar_loop:
    cmpq    %rbx, %rdx
    jge     scalar_done

    /* Scalar remainder for dot product and s update */
    vmovsd  (%r11,%rdx,8), %xmm3      /* row_j */
    vmovsd  (%r9,%rdx,8), %xmm4       /* p_j */
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0       /* accumulate scalar dot remainder */

    vmovsd  (%r15,%rdx,8), %xmm5
    vmulsd  %xmm1, %xmm3, %xmm3       /* row_j * r_i */
    vaddsd  %xmm3, %xmm5, %xmm5
    vmovsd  %xmm5, (%r15,%rdx,8)

    incq    %rdx
    jmp     scalar_loop

scalar_done:
    /* Horizontal sum of ymm2 (vector dot) + xmm0 (scalar remainder) -> q[i] */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd       %xmm3, %xmm2, %xmm2
    vhaddpd      %xmm2, %xmm2, %xmm2
    vaddsd       %xmm0, %xmm2, %xmm2
    vmovsd       %xmm2, (%r8,%rax,8)      /* q[i] = sum */

    /* Advance to next row */
    addq    %r12, %r11        /* row_ptr += m8 */
    incq    %rax              /* i++ */
    jmp     outer_loop

done:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size bicg, .-bicg
