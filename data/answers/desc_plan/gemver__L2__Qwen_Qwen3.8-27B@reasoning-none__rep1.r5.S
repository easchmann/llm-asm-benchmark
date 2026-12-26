    .text
    .globl gemver
    .type gemver, @function
    .cfi_startproc

    /*
    void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z);
    
    System V calling convention:
    %rdi: n
    %xmm0: alpha (double)
    %xmm1: beta (double)
    %rdx: A
    %rcx: u1
    %r8: v1
    %r9: u2
    %stack[0]: v2
    %stack[8]: w
    %stack[16]: x
    %stack[24]: y
    %stack[32]: z
    */

gemver:
    pushq   %rbp
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %rbp, 0
    pushq   %rbx
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %rbx, 0
    pushq   %r12
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %r12, 0
    pushq   %r13
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %r13, 0
    pushq   %r14
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %r14, 0
    pushq   %r15
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %r15, 0
    pushq   %r10
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %r10, 0
    pushq   %r11
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %r11, 0

    subq    $16, %rsp
    .cfi_adjust_cfa_offset 16
    leaq    16(%rsp), %rbp
    .cfi_def_cfa_register %rbp

    /* Save arguments to callee-saved or temp regs */
    /* %r14 = n */
    movq    %rdi, %r14

    /* %r12 = A */
    movq    %rdx, %r12

    /* %r13 = u1 */
    movq    %rcx, %r13

    /* %r15 = v1 */
    movq    %r8, %r15

    /* %rbx = u2 */
    movq    %r9, %rbx

    /* %r10 = v2 (from stack[0]) */
    movq    48(%rsp), %r10

    /* %r11 = w (from stack[8]) */
    movq    56(%rsp), %r11

    /* %r9 = x (from stack[16]) - reusing %r9 */
    movq    64(%rsp), %r9

    /* %r8 = y (from stack[24]) - reusing %r8 */
    movq    72(%rsp), %r8

    /* %rcx = z (from stack[32]) */
    movq    80(%rsp), %rcx

    /* %xmm2 = alpha */
    vmovsd  %xmm0, %xmm2

    /* %xmm3 = beta */
    vmovsd  %xmm1, %xmm3

    /* Check if n == 0 (though problem says n >= 1, good practice) */
    cmpq    $0, %r14
    je      .Ldone

    /* ============================================================ */
    /* Stage 1: A = A + u1*v1^T + u2*v2^T */
    /* For each row i:
       u1i = u1[i]
       u2i = u2[i]
       For each col j:
          A[i][j] += u1i * v1[j] + u2i * v2[j]
    */
    xorq    %rax, %rax          /* i = 0 */

.Lstage1_outer:
    cmpq    %r14, %rax
    jge     .Lstage1_done

    /* Calculate offset for A row i */
    movq    %rax, %rdx
    imulq   %r14, %rdx
    leaq    0(%r12,%rdx,8), %rdx  /* rdx = &A[i][0] */

    /* Load u1[i] and u2[i] and broadcast */
    vbroadcastsd (%r13,%rax,8), %ymm4   /* u1i */
    vbroadcastsd (%rbx,%rax,8), %ymm5   /* u2i */

    /* Initialize pointers for v1, v2 */
    movq    %r15, %rsi          /* rsi = v1 */
    movq    %r10, %rdi          /* rdi = v2 */

    xorq    %r11, %r11          /* j = 0 (using r11 as loop counter, clobbering w ptr but we have it in stack or can reload) 
                                    Actually, we stored w in r11. Let's use a different reg for j to avoid clobbering w pointer unnecessarily?
                                    Wait, I saved w to r11. I should not clobber it.
                                    Let's use %r11 for w and keep it safe.
                                    Use %r10? No, r10 is v2.
                                    Use %rax? No, rax is i.
                                    Use %rcx? No, rcx is z.
                                    Use %rdx? No, rdx is A row ptr.
                                    Use %rsi? No, rsi is v1.
                                    Use %rdi? No, rdi is v2.
                                    
                                    We have callee saved: r12(A), r13(u1), r14(n), r15(v1), rbx(u2), rbp(frame).
                                    Caller saved: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, r12, r13, r14, r15.
                                    Wait, I pushed r10 and r11. So they are callee saved now in my context? No, I pushed them to preserve caller state.
                                    Inside the function, I can use r10 and r11 freely if I restore them at the end.
                                    I saved v2 to r10 and w to r11.
                                    I need a loop counter for j.
                                    Let's use %r11 for w, and use %r10 for v2.
                                    Let's use %rax for i, and let's use %r12? No.
                                    Let's just use %r11 for the j loop counter, and reload w from stack or keep w in a different reg?
                                    I stored w in r11. If I clobber r11, I lose w.
                                    Let's store w in %rbp? No, rbp is frame.
                                    Let's store w in %r12? No, r12 is A.
                                    Let's just load w from stack when we need it in Stage 3. For Stage 1 and 2, we don't need w.
                                    So I can use %r11 as a general temp.
                                    But I saved w to r11. I will just ignore r11 content until Stage 3 and reload it.
                                    Actually, better not to save w to r11 if I clobber r11.
                                    Let's re-map:
                                    r10 = v2
                                    r11 = w (save it)
                                    
                                    For Stage 1 inner loop, I need j.
                                    I can use %rax for i, and I can use %rcx for j? No, rcx is z.
                                    I can use %rdx for j? No, rdx is A row ptr.
                                    I can use %rsi for j? No, rsi is v1.
                                    I can use %rdi for j? No, rdi is v2.
                                    
                                    Let's use %r11 as the j counter, and I will reload w from stack in Stage 3.
                                    So:
                                    r11 = j (temp)
                                    w is effectively saved at 56(%rsp) or wherever, but I loaded it to r11.
                                    If I clobber r11, I must reload w from the original stack location 56(%rsp).
                                    Yes, that's fine.
                                */

.Lstage1_inner:
    cmpq    %r14, %r11
    jge     .Lstage1_next_i

    /* Check tail */
    movq    %r14, %rax
    subq    %r11, %rax
    cmpq    $4, %rax
    jl      .Lstage1_tail

    /* Vectorized part: 4 elements */
    vmovupd (%rsi,%r11,8), %ymm6  /* v1[j..j+3] */
    vmovupd (%rdi,%r11,8), %ymm7  /* v2[j..j+3] */
    vmovupd (%rdx,%r11,8), %ymm8  /* A[i][j..j+3] */

    vmulpd  %ymm4, %ymm6, %ymm6   /* u1i * v1 */
    vmulpd  %ymm5, %ymm7, %ymm7   /* u2i * v2 */
    vaddpd  %ymm6, %ymm7, %ymm6   /* sum */
    vaddpd  %ymm6, %ymm8, %ymm8   /* A + sum */
    vmovupd %ymm8, (%rdx,%r11,8)  /* Store */

    addq    $4, %r11
    jmp     .Lstage1_inner

.Lstage1_tail:
    /* Scalar part */
    cmpq    %r14, %r11
    jge     .Lstage1_next_i

    vmovsd  (%rsi,%r11,8), %xmm6
    vmovsd  (%rdi,%r11,8), %xmm7
    vmovsd  (%rdx,%r11,8), %xmm8

    vmulsd  %xmm4, %xmm6, %xmm6
    vmulsd  %xmm5, %xmm7, %xmm7
    vaddsd  %xmm6, %xmm7, %xmm6
    vaddsd  %xmm6, %xmm8, %xmm8
    vmovsd  %xmm8, (%rdx,%r11,8)

    addq    $1, %r11
    jmp     .Lstage1_inner

.Lstage1_next_i:
    addq    $1, %rax
    jmp     .Lstage1_outer

.Lstage1_done:
    /* ============================================================ */
    /* Stage 2: x = x + beta * A^T y + z */
    /* For each k (0 to n-1):
       sum = 0
       For j (0 to n-1):
          sum += A[j][k] * y[j]
       x[k] = x[k] + beta * sum + z[k]
    */
    xorq    %rax, %rax          /* k = 0 */

.Lstage2_outer:
    cmpq    %r14, %rax
    jge     .Lstage2_done

    /* k = rax */
    vmovsd  %xmm3, %xmm0        /* acc = 0? No, acc = 0.0 */
    xorpd   %xmm0, %xmm0        /* acc = 0 */

    xorq    %rdx, %rdx          /* j = 0 */

.Lstage2_inner:
    cmpq    %r14, %rdx
    jge     .Lstage2_finish_k

    /* A[j][k] is at A + (j*n + k)*8 */
    movq    %rdx, %rsi
    imulq   %r14, %rsi
    addq    %rax, %rsi          /* index = j*n + k */
    
    vmovsd  0(%r12,%rsi,8), %xmm1  /* A[j][k] */
    vmovsd  0(%r8,%rdx,8), %xmm2   /* y[j] */
    
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $1, %rdx
    jmp     .Lstage2_inner

.Lstage2_finish_k:
    /* x[k] += beta * acc + z[k] */
    vmovsd  %xmm3, %xmm1        /* beta */
    vmulsd  %xmm0, %xmm1, %xmm1 /* beta * acc */
    
    vmovsd  0(%r9,%rax,8), %xmm2 /* x[k] */
    vaddsd  %xmm1, %xmm2, %xmm2 /* x[k] + beta*acc */
    
    vmovsd  0(%rcx,%rax,8), %xmm1 /* z[k] */
    vaddsd  %xmm1, %xmm2, %xmm2 /* + z[k] */
    
    vmovsd  %xmm2, 0(%r9,%rax,8) /* store to x[k] */

    addq    $1, %rax
    jmp     .Lstage2_outer

.Lstage2_done:
    /* ============================================================ */
    /* Stage 3: w = w + alpha * A x */
    /* For each i (0 to n-1):
       sum = 0
       For j (0 to n-1):
          sum += A[i][j] * x[j]
       w[i] = w[i] + alpha * sum
    */
    xorq    %rax, %rax          /* i = 0 */

.Lstage3_outer:
    cmpq    %r14, %rax
    jge     .Ldone

    /* i = rax */
    /* A row i starts at A + i*n */
    movq    %rax, %rdx
    imulq   %r14, %rdx
    leaq    0(%r12,%rdx,8), %rdx /* rdx = &A[i][0] */

    xorpd   %xmm0, %xmm0        /* acc = 0 */
    xorq    %r11, %r11          /* j = 0 (r11 is free, w is in r11 but we will reload w? 
                                   Wait, r11 holds w pointer from prologue.
                                   We need w[i] at the end.
                                   We can keep w pointer in r11.
                                   But we use r11 as j counter here.
                                   So we must reload w pointer before using it?
                                   Or use a different register for j.
                                   Let's use %r11 for j, and reload w from stack 56(%rsp) before the final update?
                                   Or just store w pointer in a different reg.
                                   I have %r10 (v2), %r8 (y), %r9 (x), %rcx (z), %rbx (u2), %r15 (v1), %r13 (u1), %r12 (A), %r14 (n).
                                   I need a register for w.
                                   I saved w to r11.
                                   If I clobber r11, I must reload.
                                   Let's just use %r11 as j counter and reload w into %r11 at the start of the "finish" part?
                                   No, r11 is clobbered in the loop.
                                   Let's reload w into %r11 right after the loop?
                                   movq 56(%rsp), %r11.
                                   That's one extra load. Acceptable.
                                */

.Lstage3_inner:
    cmpq    %r14, %r11
    jge     .Lstage3_finish_i

    /* Tail check */
    movq    %r14, %rax
    subq    %r11, %rax
    cmpq    $4, %rax
    jl      .Lstage3_tail

    /* Vectorized */
    vmovupd (%rdx,%r11,8), %ymm1  /* A[i][j..j+3] */
    vmovupd 0(%r9,%r11,8), %ymm2  /* x[j..j+3] */
    
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0   /* acc += A*x */

    addq    $4, %r11
    jmp     .Lstage3_inner

.Lstage3_tail:
    cmpq    %r14, %r11
    jge     .Lstage3_finish_i

    vmovsd  (%rdx,%r11,8), %xmm1
    vmovsd  0(%r9,%r11,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $1, %r11
    jmp     .Lstage3_inner

.Lstage3_finish_i:
    /* Reduce ymm0 to scalar acc */
    /* ymm0 = [acc0, acc1, acc2, acc3] */
    vmovsd  %xmm0, %xmm1
    vpermilpd $8, %ymm0, %ymm2   /* [acc1, acc0, acc3, acc2] */
    vextractf128 $1, %ymm2, %xmm2
    vaddpd  %xmm1, %xmm2, %xmm1 /* low: acc0+acc1, high: acc2+acc3? No, permilpd 8 swaps 0,1 and 2,3.
                                 ymm0: a0 a1 a2 a3
                                 permilpd 8: a1 a0 a3 a2
                                 extract high: a3 a2
                                 xmm1 (from xmm0) has a0 a1
                                 add: a0+a1, a3+a2.
                                 Need a0+a1+a2+a3.
                                 Let's do it carefully.
                                */
    /* Better reduction:
       ymm0: a0 a1 a2 a3
       shufpd 1, ymm0, ymm1 -> a1 a0 a3 a2
       vextractf128 1, ymm1, xmm1 -> a3 a2
       vaddpd xmm0, xmm1, xmm0 -> (a0+a3) (a1+a2)
       vaddsd xmm0, xmm0[1], xmm0 -> (a0+a3)+(a1+a2)
    */
    vmovapd %ymm0, %ymm1
    vshufpd $1, %ymm1, %ymm1     /* a1 a0 a3 a2 */
    vextractf128 $1, %ymm1, %xmm1 /* a3 a2 */
    vaddpd  %xmm0, %xmm1, %xmm0  /* a0+a3, a1+a2 */
    vaddsd  %xmm0, %xmm0, %xmm0  /* (a0+a3) + (a1+a2) */

    /* w[i] += alpha * acc */
    vmovsd  %xmm2, %xmm1         /* alpha */
    vmulsd  %xmm0, %xmm1, %xmm1  /* alpha * acc */
    
    /* Reload w pointer */
    movq    56(%rsp), %r11       /* w */
    
    vmovsd  0(%r11,%rax,8), %xmm2 /* w[i] */
    vaddsd  %xmm1, %xmm2, %xmm2 /* w[i] + ... */
    vmovsd  %xmm2, 0(%r11,%rax,8)

    addq    $1, %rax
    jmp     .Lstage3_outer

.Ldone:
    addq    $16, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .cfi_endproc
    .size gemver, .-gemver
