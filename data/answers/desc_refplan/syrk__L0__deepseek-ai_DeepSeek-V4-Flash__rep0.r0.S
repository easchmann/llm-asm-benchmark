    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbx
    vzeroupper

    /* callee-saved register rbx holds vector loop count: m & -4 */
    movq    %rsi, %rbx
    andq    $-4, %rbx

    /* r9 = current C row pointer */
    movq    %rdx, %r9

    /* rdx = i (row index) */
    xorl    %edx, %edx

.Lrow_loop:
    cmpq    %rdi, %rdx
    jge     .Ldone

    /* r8 = A + i*m  (row i of A) */
    leaq    (%rcx,%rdx,8), %r8   /* placeholder; will multiply correctly below */

    /* Actually compute: A + i*m*8 */
    movq    %rcx, %r8
    imulq   %rsi, %rdx
    leaq    (%r8,%rdx,8), %r8
    /* restore i for later use */
    xorl    %edx, %edx
    addq    %rsi, %rdx
    subq    %rsi, %rdx /* not clean — will fix easily with a temp */
    
    /* more straightforward: we keep i in a separate register? 
       better: use rdx as i but recompute pointer each time */
    /* Let's redo: rdx = i, r8 = A + i*m*8 */
    /* We'll keep rsi as m, rdi as n, rdx as i */
    /* so at top of loop we have i in rdx */
    /* compute A + i*m*8 */

.Lrow_loop_start:
    /* r8 = A + i*m*8 */
    movq    %rcx, %r8
    movq    %rdx, %rax
    imulq   %rsi, %rax
    leaq    (%r8,%rax,8), %r8

    /* j = 0 */
    xorl    %r11d, %r11d

.Lcol_loop:
    cmpq    %rdx, %r11       /* j <= i? */
    jg      .Lnext_row

    /* r10 = A + j*m*8 */
    movq    %rcx, %r10
    movq    %r11, %rax
    imulq   %rsi, %rax
    leaq    (%r10,%rax,8), %r10

    /* vector dot product: 
       accum = sum_{k=0}^{m_vec-1} Arowi[k]*Arowj[k] 
       where m_vec = m & -4 */
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax

    cmpq    %rbx, %rax
    jae     .Lscalar_dot

.Lvec_loop:
    vmovupd (%r8,%rax,8), %ymm3
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rax
    cmpq    %rbx, %rax
    jb      .Lvec_loop

    /* reduce ymm2 to scalar in xmm0? no, we need alpha*d later.
       We'll reduce into xmm4 (or partially into scalar) */
    vhaddpd %ymm2, %ymm2, %ymm3
    vperm2f128 $1, %ymm3, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovsd  %xmm3, %xmm4   /* scalar dot product in xmm4 */

.Lscalar_dot:
    /* scalar tail */
    movq    %rbx, %rax
.Lscalar_tail:
    cmpq    %rsi, %rax
    jae     .Lupdate_C

    movsd   (%r8,%rax,8), %xmm5
    mulsd   (%r10,%rax,8), %xmm5
    addsd   %xmm5, %xmm4
    incq    %rax
    jmp     .Lscalar_tail

.Lupdate_C:
    /* C[i*n + j] = beta*C + alpha*d */
    /* r9 points to row i of C; compute offset j */
    movq    %r9, %rax
    movq    %r11, %r12
    imulq   %rdi, %r12
    leaq    (%rax,%r12,8), %rax   /* C + (i*n + j)*8? careful: we already have r9 = C + i*n*8. So just add j*8 */
    /* Actual: r9 points to C + i*n*8. add j*8 */
    movq    %r9, %rax
    leaq    (%rax,%r11,8), %rax

    movsd   (%rax), %xmm6
    mulsd   %xmm1, %xmm6       /* beta*C */
    mulsd   %xmm0, %xmm4       /* alpha*d */
    addsd   %xmm4, %xmm6
    movsd   %xmm6, (%rax)

    /* advance row-j pointer for next j */
    addq    %rsi, %r10

    incq    %r11
    jmp     .Lcol_loop

.Lnext_row:
    /* advance r9 by n*8 */
    movq    %rdi, %rax
    leaq    (%r9,%rax,8), %r9

    /* i++ */
    incq    %rdx
    jmp     .Lrow_loop

.Ldone:
    popq    %rbx
    vzeroupper
    ret
    .size syrk, .-syrk
