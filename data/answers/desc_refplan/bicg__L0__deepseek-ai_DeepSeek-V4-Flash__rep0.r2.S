    .text
    .globl bicg
    .type bicg, @function
bicg:
    /* System V: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p */
    /* 7th arg r is at 8(%rsp) */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    8(%rsp), %r10          /* r10 = r */

    /* Clear s: vector part then scalar part */
    xorl    %eax, %eax
    movq    %rdi, %r11
    andq    $-4, %r11              /* r11 = m & ~3 */

    vxorps  %ymm0, %ymm0, %ymm0
.Lclear_s_vec:
    cmpq    %r11, %rax
    jge     .Lclear_s_scalar
    vmovups %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lclear_s_vec

.Lclear_s_scalar:
    cmpq    %rdi, %rax
    jge     .Lrows_loop
    movsd   %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lclear_s_scalar

.Lrows_loop:
    /* outer loop over rows, n rows */
    xorl    %eax, %eax            /* i = 0 (use rax as row counter) */
    movq    %rdx, %r13            /* row pointer = A */
.Lrow_start:
    cmpq    %rsi, %rax
    jge     .Ldone

    /* q[i] = 0.0, reset acc register */
    vxorps  %ymm2, %ymm2, %ymm2   /* acc vector for dot product */

    /* broadcast r[i] */
    movsd   (%r10,%rax,8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    /* Vector loop over columns, j = 0 to r11-1 step 4 */
    xorl    %ebx, %ebx            /* j = 0 (use rbx as column counter) */
.Lvec_col_loop:
    cmpq    %r11, %rbx
    jge     .Lscalar_col_start

    /* load A row + 4 doubles */
    vmovupd (%r13,%rbx,8), %ymm4
    /* ymm4 = A[i][j..j+3] */

    /* dot product: ymm2 += A * p[j..j+3] */
    vmovupd (%r9,%rbx,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    /* s[j..j+3] += A * r[i] */
    vmulpd  %ymm3, %ymm4, %ymm5
    vmovupd (%rcx,%rbx,8), %ymm4
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rbx,8)

    addq    $4, %rbx
    jmp     .Lvec_col_loop

.Lscalar_col_start:
    /* reduce ymm2 to scalar */
    vhaddpd %ymm2, %ymm2, %ymm2
    vperm2f128 $1, %ymm2, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovsd  %xmm2, (%r8,%rax,8)

    /* scalar tail for columns j = r11 .. m-1 */
.Lscalar_col_loop:
    cmpq    %rdi, %rbx
    jge     .Lrow_done

    /* load A[i][j] */
    movsd   (%r13,%rbx,8), %xmm4

    /* q[i] += A * p[j] */
    movsd   (%r9,%rbx,8), %xmm5
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm2
    movsd   %xmm2, (%r8,%rax,8)

    /* s[j] += A * r[i] */
    mulsd   %xmm3, %xmm4
    addsd   (%rcx,%rbx,8), %xmm4
    movsd   %xmm4, (%rcx,%rbx,8)

    incq    %rbx
    jmp     .Lscalar_col_loop

.Lrow_done:
    /* next row: advance A by m*8 bytes, r and q by 8 */
    leaq    (%r13,%rdi,8), %r13
    incq    %rax
    jmp     .Lrow_start

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size bicg, .-bicg
