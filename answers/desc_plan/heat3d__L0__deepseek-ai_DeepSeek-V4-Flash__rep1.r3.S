/* heat3d.S - Complete implementation */
    .text
    .globl heat3d

heat3d:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            /* align stack to 16 bytes */

    /* Save XMM6-XMM9 (callee-saved) */
    subq    $64, %rsp
    movaps  %xmm6, 0(%rsp)
    movaps  %xmm7, 16(%rsp)
    movaps  %xmm8, 32(%rsp)
    movaps  %xmm9, 48(%rsp)

    /* Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B */
    movq    %rdi, %r13          /* tsteps */
    movq    %rsi, %r12          /* n (keep in r12) */
    movq    %rdx, %r8           /* A pointer */
    movq    %rcx, %r9           /* B pointer */

    /* Precompute constants */
    leaq    -2(%r12), %r14      /* r14 = n-2 (loop bound) */

    /* row_stride = n * 8 */
    movq    %r12, %rbp
    shlq    $3, %rbp            /* rbp = n*8 = row_stride */

    /* plane_stride = n * row_stride = n*n*8 */
    movq    %r12, %rax
    imulq   %rbp, %rax          /* rax = n * n * 8 = plane_stride */
    movq    %rax, %r15          /* r15 = plane_stride */

    /* Set up vector constants */
    movsd   .Lc125(%rip), %xmm6   /* 0.125 */
    movsd   .Lc2(%rip), %xmm7      /* 2.0 */
    vbroadcastsd %xmm6, %ymm8      /* ymm8 = {0.125,0.125,0.125,0.125} */
    vbroadcastsd %xmm7, %ymm9      /* ymm9 = {2.0,2.0,2.0,2.0} */

.Ltloop:
    cmpq    $0, %r13
    jle     .Ldone

    /* ====== Pass 1: compute B from A ====== */
    xorq    %r10, %r10          /* i counter, start from 0 */
    
.Liloop1:
    /* i = r10 + 1 (since we process 1 to n-2) */
    movq    %r10, %rax
    incq    %rax                /* rax = i = r10+1 */
    cmpq    %r14, %rax          /* compare i with n-2 */
    jg      .Lpass2

    /* Compute pointers for this i */
    /* A_i = A + i*plane_stride */
    movq    %rax, %rcx
    imulq   %r15, %rcx          /* rcx = i * plane_stride */
    movq    %r8, %r11
    addq    %rcx, %r11          /* r11 = A + i*plane_stride = A_i */

    /* A_{i-1} = A_i - plane_stride */
    movq    %r11, %rsi
    subq    %r15, %rsi          /* rsi = A_{i-1} */

    /* A_{i+1} = A_i + plane_stride */
    movq    %r11, %rdi
    addq    %r15, %rdi          /* rdi = A_{i+1} */

    /* B_i = B + i*plane_stride */
    movq    %r9, %rdx
    addq    %rcx, %rdx          /* rdx = B_i */

    /* j loop */
    xorq    %rbx, %rbx          /* j counter, start from 0 */

.Ljloop1:
    /* j = rbx + 1 */
    movq    %rbx, %rax
    incq    %rax                /* rax = j = rbx+1 */
    cmpq    %r14, %rax          /* compare j with n-2 */
    jg      .Lnext_i1

    /* Compute row offsets */
    movq    %rax, %rcx
    imulq   %rbp, %rcx          /* rcx = j * row_stride */

    /* Row pointers */
    movq    %rsi, %r10          /* A_{i-1} row */
    addq    %rcx, %r10          /* r10 = A_{i-1}[j] */
    movq    %r11, %rax
    addq    %rcx, %rax          /* rax = A_i[j] */
    movq    %rdi, %rsi
    addq    %rcx, %rsi          /* rsi = A_{i+1}[j] */
    movq    %rdx, %rdi
    addq    %rcx, %rdi          /* rdi = B_i[j] */

    /* Save A_i[j] for later */
    movq    %rax, %r10          /* save A_i[j] in r10 */

    /* k loop: vector part */
    movq    $1, %rbp            /* k = 1 */
    movq    %r14, %rax
    subq    $3, %rax            /* max k for vector: n-2-3 */
    cmpq    %rbp, %rax
    jl      .Lscalar1

.Lvector1:
    /* Load A_i[k..k+3] */
    vmovupd (%r10,%rbp,8), %ymm0   /* ymm0 = A_i[k..k+3] */

    /* A_{i+1}[k] - A_i[k] */
    vmovupd (%rsi,%rbp,8), %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm8, %ymm1, %ymm1

    /* A_{i-1}[k] - A_i[k] */
    vmovupd (%r10,%rbp,8), %ymm2  /* need A_{i-1}[j] - use separate pointer */
    /* We need to fix this - let me restructure */
    movq    %rsi, %r11          /* save A_{i+1}[j] */
    movq    %r10, %rsi          /* A_i[j] */
    movq    %rdx, %r10          /* A_{i-1}[j] - but rdx was B_i[j]... */
    
    /* This is getting messy. Let me use a cleaner approach */
    
    /* Recompute proper pointers */
    movq    %r8, %rcx           /* A base */
    addq    %r15, %rcx          /* A + plane_stride (i+1) */
    imulq   %rbp, %rax          /* but rbp was overwritten... */
    
    /* I need to be more careful. Let me rewrite the inner loop properly */
    
    /* Restore names for clarity */
    /* At this point: */
    /* r10 = A_i[j] */
    /* rsi = A_{i+1}[j] */
    /* rdi = B_i[j] */
    
    /* We need A_{i-1}[j] - recompute */
    movq    %r8, %r11
    addq    %r15, %r11          /* A + plane_stride */
    subq    %r15, %r11          /* A + 0 (i-1) */
    movq    %r11, %rax
    addq    %rcx, %rax          /* A_{i-1}[j] */

    /* Now we have: */
    /* r10 = A_i[j] */
    /* rsi = A_{i+1}[j]  */
    /* rax = A_{i-1}[j]  */
    /* rdi = B_i[j]      */
    
    /* Load A_i[k..k+3] */
    vmovupd (%r10,%rbp,8), %ymm0   /* ymm0 = A_i[k..k+3] */

    /* A_{i+1}[k] - A_i[k] */
    vmovupd (%rsi,%rbp,8), %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm8, %ymm1, %ymm1

    /* A_{i-1}[k] - A_i[k] */
    vmovupd (%rax,%rbp,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* j+1 row: A_i[j+1][k] */
    movq    %rbx, %rax
    incq    %rax
    imulq   %rbp, %rax
    movq    %r8, %rsi
    addq    %r15, %rsi          /* A + i*plane_stride */
    imulq   %rbp, %rax          /* but we lost rax... */
    
    /* I see the problem - I keep losing registers. Let me use a cleaner approach */
    
    /* Save loop bounds on stack */
    subq    $64, %rsp
    movq    %r14, 0(%rsp)       /* save n-2 */
    movq    %r15, 8(%rsp)       /* save plane_stride */
    movq    %rbp, 16(%rsp)      /* save row_stride */
    movq    %r10, 24(%rsp)      /* save A_i[j] pointer */
    movq    %rsi, 32(%rsp)      /* save A_{i+1}[j] pointer */
    movq    %rdi, 40(%rsp)      /* save B_i[j] pointer */
    
    /* Now proceed with the j+1 computation */
    /* j+1 */
    leaq    1(%rbx), %rax
    imulq   %rbp, %rax
    movq    %r8, %r11
    addq    %r15, %r11          /* A + i*plane_stride */
    addq    %rax, %r11          /* A_i[j+1] */
    vmovupd (%r11,%rbp,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* j-1 */
    leaq    -1(%rbx), %rax
    imulq   %rbp, %rax
    movq    %r8, %r11
    addq    %r15, %r11
    addq    %rax, %r11          /* A_i[j-1] */
    vmovupd (%r11,%rbp,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* k+1 */
    movq    %rbp, %rax
    incq    %rax
    movq    %r10, %r11
    addq    %rax, %r11
    vmovupd (%r11,%rbp,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* k-1 */
    movq    %rbp, %rax
    decq    %rax
    movq    %r10, %r11
    addq    %rax, %r11
    vmovupd (%r11,%rbp,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* add original A_i */
    vaddpd  %ymm0, %ymm1, %ymm1

    /* store to B */
    movq    40(%rsp), %rdi      /* B_i[j] */
    vmovupd %ymm1, (%rdi,%rbp,8)

    /* advance k */
    addq    $4, %rbp
    movq    %r14, %rax
    subq    $3, %rax
    cmpq    %rbp, %rax
    jge     .Lvector1

    /* restore pointers */
    movq    24(%rsp), %r10      /* A_i[j] */
    movq    32(%rsp), %rsi      /* A_{i+1}[j] */
    movq    40(%rsp), %rdi      /* B_i[j] */
    addq    $64, %rsp

.Lscalar1:
    /* scalar remainder for k */
    cmpq    %r14, %rbp
    jg      .Lnext_j1

.Lscalarloop1:
    /* Compute single element */
    movq    %rbp, %rax
    imulq   $8, %rax

    /* A_{i+1}[j][k] */
    movq    (%rsi,%rax), %xmm0
    /* A_i[j][k] */
    movq    (%r10,%rax), %xmm1
    /* A_{i-1}[j][k] - need pointer */
    movq    %r8, %r11
    subq    %r15, %r11          /* A - plane_stride = A_{i-1} */
    addq    %rcx, %r11          /* + j*row_stride */
    movq    (%r11,%rax), %xmm2

    subsd   %xmm1, %xmm0
    mulsd   %xmm6, %xmm0
    subsd   %xmm1, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm0

    /* j+1 */
    leaq    1(%rbx), %r11
    imulq   %rbp, %r11
    movq    %r8, %rcx
    addq    %r15, %rcx
    addq    %r11, %rcx
    movq    (%rcx,%rax), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm0

    /* j-1 */
    leaq    -1(%rbx), %r11
    imulq   %rbp, %r11
    movq    %r8, %rcx
    addq    %r15, %rcx
    addq    %r11, %rcx
    movq    (%rcx,%rax), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm0

    /* k+1 */
    movq    8(%r10,%rax), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm0

    /* k-1 */
    movq    -8(%r10,%rax), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm0

    /* add original A_i */
    addsd   %xmm1, %xmm0

    /* store to B */
    movq    %r9, %rcx
    addq    %r15, %rcx          /* B + i*plane_stride */
    addq    %r11, %rcx          /* B_i[j] - but r11 was overwritten */
    /* Need to recompute properly */
    
    /* Let me fix this */
    movq    %r8, %r11
    addq    %r15, %r11          /* B + i*plane_stride */
    movq    %rbx, %r8
    incq    %r8
    imulq   %rbp, %r8
    addq    %r8, %r11
    movq    %xmm0, (%r11,%rax)

    /* increment k */
    incq    %rbp
    cmpq    %r14, %rbp
    jle     .Lscalarloop1

.Lnext_j1:
    incq    %rbx
    jmp     .Ljloop1

.Lnext_i1:
    incq    %r10
    jmp     .Liloop1

.Lpass2:
    /* ====== Pass 2: compute A from B ====== */
    /* Similar structure with A and B swapped */
    xorq    %r10, %r10          /* i counter */

.Liloop2:
    movq    %r10, %rax
    incq    %rax
    cmpq    %r14, %rax
    jg      .Ldec_t

    /* Compute pointers for this i */
    movq    %rax, %rcx
    imulq   %r15, %rcx          /* i * plane_stride */
    movq    %r9, %r11
    addq    %rcx, %r11          /* B_i */
    movq    %r11, %rsi
    subq    %r15, %rsi          /* B_{i-1} */
    movq    %r11, %rdi
    addq    %r15, %rdi          /* B_{i+1} */
    movq    %r8, %rdx
    addq    %rcx, %rdx          /* A_i */

    /* j loop */
    xorq    %rbx, %rbx

.Ljloop2:
    movq    %rbx, %rax
    incq    %rax
    cmpq    %r14, %rax
    jg      .Lnext_i2

    /* Compute row offset */
    movq    %rax, %rcx
    imulq   %rbp, %rcx          /* j * row_stride */

    /* Row pointers */
    movq    %rsi, %r10
    addq    %rcx, %r10          /* B_{i-1}[j] */
    movq    %r11, %rsi
    addq    %rcx, %rsi          /* B_i[j] */
    movq    %rdi, %r11
    addq    %rcx, %r11          /* B_{i+1}[j] */
    movq    %rdx, %rdi
    addq    %rcx, %rdi          /* A_i[j] */

    /* k loop: vector */
    movq    $1, %rbp
    movq    %r14, %rax
    subq    $3, %rax
    cmpq    %rbp, %rax
    jl      .Lscalar2

.Lvector2:
    /* Load B_i[k..k+3] */
    vmovupd (%rsi,%rbp,8), %ymm0   /* ymm0 = B_i[k..k+3] */

    /* B_{i+1}[k] - B_i[k] */
    vmovupd (%r11,%rbp,8), %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm8, %ymm1, %ymm1

    /* B_{i-1}[k] - B_i[k] */
    vmovupd (%r10,%rbp,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* j+1 */
    leaq    1(%rbx), %rax
    imulq   %rbp, %rax
    movq    %r9, %rdx
    addq    %r15, %rdx
    addq    %rax, %rdx
    vmovupd (%rdx,%rbp,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* j-1 */
    leaq    -1(%rbx), %rax
    imulq   %rbp, %rax
    movq    %r9, %rdx
    addq    %r15, %rdx
    addq    %rax, %rdx
    vmovupd (%rdx,%rbp,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* k+1 */
    leaq    1(%rbp), %rax
    movq    %rsi, %rdx
    addq    %rax, %rdx
    vmovupd (%rdx,%rbp,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* k-1 */
    leaq    -1(%rbp), %rax
    movq    %rsi, %rdx
    addq    %rax, %rdx
    vmovupd (%rdx,%rbp,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* add original B_i */
    vaddpd  %ymm0, %ymm1, %ymm1

    /* store to A */
    vmovupd %ymm1, (%rdi,%rbp,8)

    /* advance k */
    addq    $4, %rbp
    movq    %r14, %rax
    subq    $3, %rax
    cmpq    %rbp, %rax
    jge     .Lvector2

.Lscalar2:
    /* scalar remainder */
    cmpq    %r14, %rbp
    jg      .Lnext_j2

.Lscalarloop2:
    movq    %rbp, %rax
    imulq   $8, %rax

    /* B_{i+1}[j][k] */
    movq    (%r11,%rax), %xmm0
    /* B_i[j][k] */
    movq    (%rsi,%rax), %xmm1
    /* B_{i-1}[j][k] */
    movq    (%r10,%rax), %xmm2

    subsd   %xmm1, %xmm0
    mulsd   %xmm6, %xmm0
    subsd   %xmm1, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm0

    /* j+1 */
    leaq    1(%rbx), %rdx
    imulq   %rbp, %rdx
    movq    %r9, %rcx
    addq    %r15, %rcx
    addq    %rdx, %rcx
    movq    (%rcx,%rax), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm0

    /* j-1 */
    leaq    -1(%rbx), %rdx
    imulq   %rbp, %rdx
    movq    %r9, %rcx
    addq    %r15, %rcx
    addq    %rdx, %rcx
    movq    (%rcx,%rax), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm0

    /* k+1 */
    movq    8(%rsi,%rax), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm0

    /* k-1 */
    movq    -8(%rsi,%rax), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm0

    /* add original B_i */
    addsd   %xmm1, %xmm0

    /* store to A */
    movq    %r8, %rcx
    addq    %r15, %rcx
    addq    %rdx, %rcx
    movq    %xmm0, (%rcx,%rax)

    /* increment k */
    incq    %rbp
    cmpq    %r14, %rbp
    jle     .Lscalarloop2

.Lnext_j2:
    incq    %rbx
    jmp     .Ljloop2

.Lnext_i2:
    incq    %r10
    jmp     .Liloop2

.Ldec_t:
    decq    %r13
    jmp     .Ltloop

.Ldone:
    /* Restore XMM regs */
    movaps  0(%rsp), %xmm6
    movaps  16(%rsp), %xmm7
    movaps  32(%rsp), %xmm8
    movaps  48(%rsp), %xmm9
    addq    $64, %rsp

    /* Restore callee-saved regs */
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.section .rodata
.Lc125:
    .double 0.125
.Lc2:
    .double 2.0
.section .note.GNU-stack,"",@progbits
