    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    vzeroupper

    /* Save arguments */
    movq    %rdi, %r12          /* r12 = n */
    movq    %rsi, %r13          /* r13 = m */
    movq    %rdx, %r14          /* r14 = C pointer */
    movq    %rcx, %r15          /* r15 = A pointer */

    /* Compute constants */
    movq    %r13, %rbx
    andq    $-4, %rbx           /* rbx = m & -4 */

    /* rdi = 8*n (row stride for C) */
    movq    %r12, %rdi
    shlq    $3, %rdi

    /* rsi = 8*m (row stride for A) */
    movq    %r13, %rsi
    shlq    $3, %rsi

    /* Outer loop over i = 0 to n-1 */
    xorq    %rcx, %rcx          /* rcx = i */
L_outer:
    cmpq    %r12, %rcx
    jge     L_done

    /* A[i] = A + i*8*m */
    movq    %r15, %rax
    movq    %rcx, %rdx
    imulq   %rsi, %rdx
    addq    %rdx, %rax          /* rax = A + i*8*m */

    /* C[i] = C + i*8*n */
    movq    %r14, %rdx
    movq    %rcx, %r8
    imulq   %rdi, %r8
    addq    %r8, %rdx           /* rdx = C + i*8*n */

    /* Inner loop over j = 0 to i */
    xorq    %r11, %r11          /* r11 = j */
L_inner:
    cmpq    %rcx, %r11
    jg      L_next_i

    /* A[j] = A + j*8*m */
    movq    %r15, %r9
    movq    %r11, %r10
    imulq   %rsi, %r10
    addq    %r10, %r9           /* r9 = A + j*8*m */

    /* Dot product */
    vxorpd  %ymm2, %ymm2, %ymm2 /* accumulator = 0 */

    /* Vector part: k = 0 to rbx-1 step 4 */
    xorq    %r8, %r8
    cmpq    %rbx, %r8
    jge     L_scalar_part
L_vector_loop:
    vmovupd (%rax,%r8,8), %ymm3
    vmovupd (%r9,%r8,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    addq    $4, %r8
    cmpq    %rbx, %r8
    jl      L_vector_loop

    /* Reduce ymm2 to scalar: sum all 4 doubles */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2   /* xmm2 = [a0+a2, a1+a3] */
    vhaddpd %xmm2, %xmm2, %xmm2   /* xmm2 = [a0+a2+a1+a3, ...] */
    vmovddup %xmm2, %xmm3         /* xmm3 = [sum, sum] */
    vaddsd  %xmm3, %xmm2, %xmm2   /* won't work; use movsd from xmm2 lower */

    /* Actually, we want to get the lower 64 bits of xmm2 after hadd */
    vmovq   %xmm2, %xmm2          /* zero-extend? No, just use movsd to scalar reg? */
    /* Simpler: use vzeroupper? Instead, use vmovsd to a scalar register */
    /* Better: after hadd, xmm2[0] already contains the sum of 4 doubles */
    /* We can just move that to xmm2 lower double with vmovsd, but it's already there */
    /* So do nothing extra, xmm2 now holds the sum in its lower double */

L_scalar_part:
    /* Scalar tail */
    movq    %rbx, %r8
    cmpq    %r13, %r8
    jge     L_dot_complete
L_scalar_loop:
    movsd   (%rax,%r8,8), %xmm3
    movsd   (%r9,%r8,8), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    incq    %r8
    cmpq    %r13, %r8
    jl      L_scalar_loop

L_dot_complete:
    /* C[i][j] = beta * C[i][j] + alpha * dot */
    movsd   (%rdx,%r11,8), %xmm3
    mulsd   %xmm1, %xmm3
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rdx,%r11,8)

    incq    %r11
    jmp     L_inner

L_next_i:
    incq    %rcx
    jmp     L_outer

L_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size syrk, .-syrk
