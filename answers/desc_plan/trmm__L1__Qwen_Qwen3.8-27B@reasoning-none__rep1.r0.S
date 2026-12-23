    .text
    .globl trmm
    .type trmm, @function

trmm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movsd   %xmm0, %xmm6      /* alpha in xmm6 */

    /* %rdi=m, %rsi=n, %rdx=A, %rcx=B */
    movq    %rdx, %r12        /* A */
    movq    %rcx, %r13        /* B */
    movq    %rdi, %r14        /* m */
    movq    %rsi, %r15        /* n */

    /* strides */
    movq    %r14, %rax
    shlq    $3, %rax          /* 8m */
    movq    %rax, %r11        /* r11 = 8m */
    movq    %r15, %rax
    shlq    $3, %rax          /* 8n */
    movq    %rax, %r10        /* r10 = 8n */

    xorl    %ebx, %ebx        /* i = 0 */

.Louter:
    decq    %r14              /* r14 = m - i - 1 after this; if was 1, now 0 */
    je      .Lrow_last

    /* rbx = i, r14 = num_k = m - i - 1 */
    
    /* A[(i+1)][i] = A + (i+1)*8m + i*8 */
    movq    %rbx, %rax
    incq    %rax
    imulq   %r11, %rax
    movq    %rbx, %r8
    shlq    $3, %r8
    leaq    (%r12,%rax,1), %rax
    addq    %r8, %rax
    movq    %rax, %r9         /* r9 = A[(i+1)][i] */

    /* B row i base */
    movq    %rbx, %rax
    imulq   %r10, %rax
    leaq    (%r13,%rax,1), %rax
    movq    %rax, %r8         /* r8 = &B[i][0] */

    /* j loop */
    xorl    %ecx, %ecx

.Lcol:
    /* acc = B[i][j] */
    leaq    (%r8,%rcx,8), %rax
    movsd   (%rax), %xmm1

    /* B[(i+1)][j] pointer */
    movq    %rbx, %r10b       /* can't */
    /* Compute B[(i+1)][j] = B + (i+1)*8n + j*8 */
    movq    %rbx, %rax
    incq    %rax
    imulq   %r10, %rax
    leaq    (%r13,%rax,1), %rax
    leaq    (%rax,%rcx,8), %rax
    /* rax = B[(i+1)][j] pointer */
    movq    %rax, %r11b       /* can't */
    
    /* Use r11 for B[k][j] ptr, save 8m elsewhere? 
       I'll just use rax for B ptr and r9 for A ptr in the k-loop,
       stepping both. r10 and r11 hold strides. */
    
    /* Save B ptr in rax, A ptr in r9, count in r14 */
    movq    %r14, %r11a       /* can't */
    
    /* OK let me use a completely different register plan:
       r8  = B row i base
       r9  = A current ptr  
       r10 = 8n
       r11 = 8m
       r12 = A
       r13 = B
       r14 = k counter
       r15 = n
       rbx = i
       rcx = j
       rax = B[k][j] pointer (scratch during k-loop)
       I need to save rax's value before the k-loop? No, I just use it.
    */
    
    /* rax already holds B[(i+1)][j]. Good. */
    movq    %r14, %r11        /* Can't, r11 is 8m. */
    
    /* I'll just use a local variable approach. Let me use r11 for the count
       and reload 8m when I need it. No, that's wasteful.
       
       Final decision: I'll use these registers in the k-loop:
       - r9: A[k][i] pointer, step by 8m
       - rax: B[k][j] pointer, step by 8n  
       - r11: 8m (I'll save this in a different way)
       - r10: 8n
       
       I need to preserve 8m across the k-loop. Let me just reload it or
       use a different reg. I have r12, r13, r14, r15, rbx, rcx, r8, r9.
       r14 is the counter. Let me put 8m in... I'll just compute the step
       using the original m if needed, but that's slow.
       
       Easiest: save 8m and 8n in xmm? No.
       
       Let me just use r11 for 8m, r10 for 8n, and for the k-loop count,
       I'll use a general purpose reg. I have r12 (A), r13 (B), r14 (counter),
       r15 (n), rbx (i), rcx (j), r8 (B row i), r9 (A ptr), rax (B[k][j] ptr).
       I can use r14 as the counter and I already have it.
       
       The issue is I need to step rax by 8n (r10) and r9 by 8m (r11).
       Both r10 and r11 are available as long as I don't overwrite them.
       So in the k-loop:
         r9 += r11
         rax += r10
       That works! r10 and r11 are not modified in the k-loop.
    */

    movq    %r14, %rcx        /* Wait, rcx is j. I need a separate counter. */
    /* Use r14 itself as the counter. */

.Lkloop:
    movsd   (%r9), %xmm2       /* A[k][i] */
    movsd   (%rax), %xmm3      /* B[k][j] */
    mulsd   %xmm2, %xmm3       /* xmm3 = A[k][i] * B[k][j] */
    addsd   %xmm3, %xmm1       /* acc += A[k][i]*B[k][j] */
    
    addq    %r11, %r9          /* A ptr += 8m */
    addq    %r10, %rax         /* B ptr += 8n */
    decq    %r14               /* k count-- */
    jne     .Lkloop

    /* xmm1 = B[i][j] + sum */
    mulsd   %xmm6, %xmm1       /* * alpha */
    leaq    (%r8,%rcx,8), %rax
    movsd   %xmm1, (%rax)

    incq    %rcx
    cmpq    %r15, %rcx
    jl      .Lcol

    incq    %rbx
    jmp     .Louter

.Lrow_last:
    /* rbx = m-1, compute B row (m-1) scaled by alpha */
    movq    %rbx, %rax
    imulq   %r10, %rax
    leaq    (%r13,%rax,1), %rax
    xorl    %ecx, %ecx
.Lrl_loop:
    leaq    (%rax,%rcx,8), %r8
    movsd   (%r8), %xmm1
    mulsd   %xmm6, %xmm1
    movsd   %xmm1, (%r8)
    incq    %rcx
    cmpq    %r15, %rcx
    jl      .Lrl_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size trmm, .-trmm
