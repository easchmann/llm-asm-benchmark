    .text
    .globl bicg
    .type bicg, @function

bicg:
    /* Save callee-saved registers we use */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load r pointer from stack: after 6 pushes, rsp+48 is original 8(%rsp)+? */
    /* Seven-argument SysV: r is at 8(%rsp) on entry. After 6 pushes, that's now 56(%rsp). */
    movq    56(%rsp), %r10      /* r */

    /* rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, r10=r */

    /* ---- Clear s (length m) ---- */
    movq    %rdi, %r11          /* r11 = m */
    xorps   %xmm0, %xmm0
    movq    $0, %rax            /* index */

clear_s_vec:
    cmpq    %r11, %rax
    jge     clear_s_done
    cmpq    $3, %r11
    jl      clear_s_scalar_only
    /* try to do 4 at a time if possible */
    movq    %r11, %rbx
    andq    $-4, %rbx           /* rbx = m & ~3 */
    /* already cleared a few? we'll just do scalar for simplicity */
clear_s_scalar_only:
    movsd   %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     clear_s_vec

clear_s_done:

    /* ---- Precompute m*8 in rbp ---- */
    imulq   $8, %rdi, %rbp      /* rbp = 8*m */

    /* ---- Main row loop ---- */
    movq    %rsi, %r12          /* row counter = n */
    movq    %rdx, %r13          /* row pointer = A */
    movq    %r10, %r14          /* r pointer */
    movq    %r8, %r15           /* q pointer */

row_loop:
    testq   %r12, %r12
    jz      done

    /* clear ymm2 accumulator */
    vxorps  %ymm2, %ymm2, %ymm2

    /* broadcast r[i] */
    vbroadcastsd (%r14), %ymm3

    /* vector part: j = 0 while j < r11 (m & ~3) */
    movq    %rdi, %r11
    andq    $-4, %r11            /* r11 = m & ~3 */
    movq    $0, %rbx             /* j = 0 */

vec_loop:
    cmpq    %r11, %rbx
    jge     scalar_start

    /* load A row + j */
    leaq    (%r13,%rbx,8), %rax
    vmovupd (%rax), %ymm4

    /* load p + j */
    leaq    (%r9,%rbx,8), %rax
    vmovupd (%rax), %ymm5

    /* ymm4 *= ymm5 (p) */
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    /* s[j..j+3] += A[i][j..j+3] * r[i] */
    leaq    (%r13,%rbx,8), %rax
    vmovupd (%rax), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm5
    leaq    (%rcx,%rbx,8), %rax
    vmovupd (%rax), %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%rax)

    addq    $4, %rbx
    jmp     vec_loop

scalar_start:
    /* reduce ymm2 to scalar sum */
    vhaddpd %ymm2, %ymm2, %ymm2
    vperm2f128 $1, %ymm2, %ymm2, %ymm4
    vaddsd  %xmm4, %xmm2, %xmm0   /* low64 + high64 */

    /* scalar part for remaining columns */
    movq    %r11, %rbx            /* j = r11 (already multiple of 4) */

scalar_loop:
    cmpq    %rdi, %rbx
    jge     store_q

    /* acc += A[i][j]*p[j] */
    leaq    (%r13,%rbx,8), %rax
    movsd   (%rax), %xmm1
    movsd   (%r9,%rbx,8), %xmm4
    mulsd   %xmm4, %xmm1
    addsd   %xmm1, %xmm0

    /* s[j] += A[i][j]*r[i] */
    movsd   (%rax), %xmm1
    mulsd   %xmm3, %xmm1
    addsd   (%rcx,%rbx,8), %xmm1
    movsd   %xmm1, (%rcx,%rbx,8)

    incq    %rbx
    jmp     scalar_loop

store_q:
    movsd   %xmm0, (%r15)         /* q[i] = scalar */

    /* advance pointers */
    addq    %rbp, %r13            /* A += m*8 */
    addq    $8, %r14              /* r++ */
    addq    $8, %r15              /* q++ */

    decq    %r12
    jmp     row_loop

done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size bicg, .-bicg
