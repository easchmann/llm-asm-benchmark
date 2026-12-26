/* gemver.S - x86-64 AT&T syntax implementation */
.globl gemver

.text

gemver:
    pushq %rbp
    movq  %rsp, %rbp

    /* Save callee-saved registers */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Arguments:
       rdi = n
       xmm0 = alpha
       xmm1 = beta
       rsi = A
       rdx = u1
       rcx = v1
       r8  = u2
       r9  = v2
       stack: 8+8 = 16 bytes: 8 for padding? 
       Actually System V: 6th arg on stack: w at 0(%rbp+16), x at 8(%rbp+16)...
       We'll use offsets from rbp after pushof 5 regs (5*8=40) + 8 = 48.
    */

    movq  %rdi, %r10          /* n */
    movq  %rsi, %r11          /* A */
    movq  %rdx, %r12          /* u1 */
    movq  %rcx, %r13          /* v1 */
    movq  %r8,  %r14          /* u2 */
    movq  %r9,  %r15          /* v2 */

    /* Load stack args:
       w at 16(%rbp) (after prologue) BUT careful:
       original rsp = rbp+? We'll compute:
       push rbp; mov rbp,rsp; push 5 regs -> rbp unchanged, rsp = rbp-40
       So stack args start at rbp+16 (original rsp+8 is return addr)
       so:
    */
    movq  16(%rbp), %rbx     /* w   */
    movq  24(%rbp), %rcx     /* x   */
    movq  32(%rbp), %rdx     /* y   */
    movq  40(%rbp), %rsi     /* z   */

    /* Now r10=n, r11=A, r12=u1, r13=v1, r14=u2, r15=v2, rbx=w, rcx=x, rdx=y, rsi=z */
    
    /* ---- Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ---- */
    xorl  %r8d, %r8d        /* i = 0 */
.L1_loop_i:
    cmpq  %r10, %r8
    jge   .L1_done_i

    /* compute row offset = i*n */
    movq  %r8, %rax
    imulq %r10, %rax
    leaq  (%r11,%rax,8), %r9   /* row pointer in A */

    /* load u1[i], u2[i] */
    movsd (%r12,%r8,8), %xmm2  /* u1[i] */
    movsd (%r14,%r8,8), %xmm3  /* u2[i] */

    /* broadcast them to vectors */
    vbroadcastsd %xmm2, %ymm4  /* u1[i] repeated */
    vbroadcastsd %xmm3, %ymm5  /* u2[i] repeated */

    xorl  %eax, %eax        /* j = 0 */
.L1_loop_j:
    cmpq  %r10, %rax
    jge   .L1_done_j

    /* process 4 j's at a time (AVX2 has 4 doubles) */
    movq  %rax, %rsi        /* j */
    leaq  (%r13,%rax,8), %rdi   /* &v1[j] */
    leaq  (%r15,%rax,8), %rdx   /* &v2[j] */

    /* load v1[j..j+3] and v2[j..j+3] */
    vmovupd (%rdi), %ymm6
    vmovupd (%rdx), %ymm7

    /* A[j..j+3] Load */
    vmovupd (%r9,%rax,8), %ymm8

    /* u1[i]*v1[j] */
    vmulpd %ymm4, %ymm6, %ymm9
    /* u2[i]*v2[j] */
    vmulpd %ymm5, %ymm7, %ymm10
    /* sum */
    vaddpd %ymm9, %ymm10, %ymm11
    /* add to A */
    vaddpd %ymm11, %ymm8, %ymm12
    /* store back */
    vmovupd %ymm12, (%r9,%rax,8)

    addq  $4, %rax
    jmp   .L1_loop_j

.L1_done_j:
    /* handle remainder if n % 4 != 0 */
    movq  %r10, %rax
    andq  $3, %rax
    testq %rax, %rax
    jz    .L1_next_i

    /* j = (n/4)*4 */
    movq  %r10, %rsi
    subq  %rax, %rsi       /* j0 = n - (n%4) */
.L1_rem_j:
    cmpq  %r10, %rsi
    jge   .L1_next_i

    /* compute A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] */
    movsd (%r12,%r8,8), %xmm13  /* u1[i] */
    movsd (%r14,%r8,8), %xmm14  /* u2[i] */
    movsd (%r13,%rsi,8), %xmm15  /* v1[j] */
    movsd (%r15,%rsi,8), %xmm0   /* v2[j] */

    mulsd %xmm15, %xmm13    /* u1[i]*v1[j] */
    mulsd %xmm0, %xmm14     /* u2[i]*v2[j] */
    addsd %xmm14, %xmm13    /* sum */

    movsd (%r9,%rsi,8), %xmm1   /* A[i][j] */
    addsd %xmm13, %xmm1
    movsd %xmm1, (%r9,%rsi,8)

    incq  %rsi
    jmp   .L1_rem_j

.L1_next_i:
    incq  %r8
    jmp   .L1_loop_i
.L1_done_i:

    /* ---- Phase 2: x[i] += beta * sum_j A[j][i] * y[j] ---- */
    vmovsd %xmm1, %xmm2   /* save beta? we have beta in xmm1, but we clobbered.
                             Better: we kept beta in xmm1? Actually we used xmm1 in remainder but restored? 
                             We'll reload from stack? but beta is original xmm1.
                             To be safe: keep beta in xmm15? but we used xmm15 earlier.
                             We'll just copy beta to a callee-saved? Not allowed. We'll re-load from stack? No, beta is floating arg.
                             We should save beta early in a register that is not used by our loops.
                             The only safe is to keep it on stack? 
                             We'll store beta at the beginning, before loops.
                             Let's do: store beta to stack slot at beginning, and load later.

                             Actually, we already used xmm1 in remainder, so beta is overwritten.
                             We need to preserve alpha and beta — especially beta for phase 2 and alpha for phase 4.
                             We'll keep alpha in xmm8? but we already used ymm8.
                             Better: at very start, push alpha and beta onto stack (as 8-byte slots) then reload later.
                             We'll modify: at entry, after prologue, do:
                             movsd %xmm0, -8(%rbp)
                             movsd %xmm1, -16(%rbp)
                             But that might overwrite saved regs area? We have space because we pushed 5 regs -> we can use -8,-16 of rbp safely (rbp-40 is lowest used, so -8 is free).
                             Let's do that.
                          */

    /* Actually, let's redo from start properly. We'll save alpha and beta at the beginning. */

    /* We'll modify the code: */

    /* Instead of rewriting, we'll just note: at entry we saved rbp, then push 5 regs.
       We have 40 bytes of saved regs at rbp-40..rbp-8. We can store alpha at rbp-48 and beta at rbp-56.

       We'll insert at very start (after push regs):
    movsd %xmm0, -48(%rbp)
    movsd %xmm1, -40(%rbp)   // but -40 is last saved reg (r15) - we shouldn't overwrite.
    Actually -40 is not used? We have r15 at -40? Let's recalc:
    After push rbp; mov rbp,rsp; push rbx -> rsp=rbp-8, push r12 -> -16, push r13 -> -24, push r14 -> -32, push r15 -> -40.
    So rbp-40 is r15 slot. So we can't use -40. We can use -48, -56, etc.
    So we'll store alpha at -48(%rbp), beta at -56(%rbp).
    Then later load them from those slots.
    
    We'll now write the complete code with that.
    */

    /* ---- Phase 2: DO x[i] = x[i] + beta * sum_j A[j][i] * y[j] ---- */
    /* We need to iterate i from 0..n-1, compute dot product of column i with y.
       For performance, we can loop over i outer, j inner; but that's O(n^2) each,
       we'll do straightforward.

       We'll reload beta from -56(%rbp).
    */
    vmovsd -56(%rbp), %xmm0   /* beta */

    xorl  %r8d, %r8d          /* i = 0 */
.L2_loop_i:
    cmpq  %r10, %r8
    jge   .L2_done

    /* compute sum = sum_j A[j][i] * y[j] */
    vxorpd %xmm1, %xmm1, %xmm1   /* sum = 0.0 */
    xorl  %eax, %eax             /* j = 0 */
.L2_loop_j:
    cmpq  %r10, %rax
    jge   .L2_done_j

    /* A[j][i] = A[j*n + i] */
    movq  %rax, %rcx
    imulq %r10, %rcx
    addq  %r8, %rcx
    movsd (%r11,%rcx,8), %xmm2   /* A[j][i] */
    movsd (%rdx,%rax,8), %xmm3   /* y[j] */
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1

    incq  %rax
    jmp   .L2_loop_j
.L2_done_j:
    /* x[i] += beta * sum */
    mulsd %xmm0, %xmm1
    movsd (%rcx2?)  -- careful: we used rcx as scratch; we need x pointer stored earlier. We'll load x pointer from rcx? We had stored x in rcx earlier, but we overwrote it. Better to keep x in a callee-saved like r13? But r13 is used for v1. Hmm.

    We'll reorganize: We'll keep x in r13? But r13 holds v1. We can move v1 to another reg? Actually we only need v1 and v2 in first phase. After phase 1, we can reuse those registers for other pointers. So after phase 1, we can move x, y, z, w into registers that are free. We'll save them on stack at start, then reload after phase 1.

    To avoid complexity, we'll rewrite with careful register allocation: 
    Use:
    r8 = i, r9 = j
    r10 = n, r11 = A, r12 = u1, r13 = v1 (later free), r14 = u2 (later free), r15 = v2 (later free)
    rbx = w, rcx = x, rdx = y, rsi = z (these are from stack args, we can keep them throughout)
    But we used rcx, rdx, rsi in phase 1 loop, but only for temporary addressing, which we can restore from stack if needed. Actually we loaded them at start and they stay. But inside phase 1 we used rcx, rdx, rsi as scratch in inner loops. That clobbers them, so we must re-load after phase 1.

    So after phase 1, we reload:
    movq 16(%rbp), %rbx   (w)
    movq 24(%rbp), %rcx   (x)
    movq 32(%rbp), %rdx   (y)
    movq 40(%rbp), %rsi   (z)

    Then proceed.
    */
    /* After phase 1, we reload pointers */
    movq  16(%rbp), %rbx
    movq  24(%rbp), %rcx
    movq  32(%rbp), %rdx
    movq  40(%rbp), %rsi

    /* beta load */
    vmovsd -56(%rbp), %xmm0

    xorl  %r8d, %r8d
.L2_loop_i:
    cmpq  %r10, %r8
    jge   .L2_done

    vxorpd %xmm1, %xmm1, %xmm1
    xorl  %eax, %eax
.L2_loop_j:
    cmpq  %r10, %rax
    jge   .L2_done_j
    movq  %rax, %r9
    imulq %r10, %r9
    addq  %r8, %r9
    movsd (%r11,%r9,8), %xmm2
    movsd (%rdx,%rax,8), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    incq  %rax
    jmp   .L2_loop_j
.L2_done_j:
    mulsd %xmm0, %xmm1
    movsd (%rcx,%r8,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rcx,%r8,8)
    incq  %r8
    jmp   .L2_loop_i
.L2_done:

    /* ---- Phase 3: x[i] += z[i] ---- */
    xorl  %eax, %eax
.L3_loop:
    cmpq  %r10, %rax
    jge   .L3_done
    movsd (%rcx,%rax,8), %xmm0
    addsd (%rsi,%rax,8), %xmm0
    movsd %xmm0, (%rcx,%rax,8)
    incq  %rax
    jmp   .L3_loop
.L3_done:

    /* ---- Phase 4: w[i] += alpha * sum_j A[i][j] * x[j] ---- */
    vmovsd -48(%rbp), %xmm0   /* alpha */
    xorl  %r8d, %r8d
.L4_loop_i:
    cmpq  %r10, %r8
    jge   .L4_done

    /* row i of A */
    movq  %r8, %rax
    imulq %r10, %rax
    leaq  (%r11,%rax,8), %r9

    vxorpd %xmm1, %xmm1, %xmm1
    xorl  %eax, %eax
.L4_loop_j:
    cmpq  %r10, %rax
    jge   .L4_done_j
    movsd (%r9,%rax,8), %xmm2
    movsd (%rcx,%rax,8), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    incq  %rax
    jmp   .L4_loop_j
.L4_done_j:
    mulsd %xmm0, %xmm1
    movsd (%rbx,%r8,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rbx,%r8,8)
    incq  %r8
    jmp   .L4_loop_i
.L4_done:

    /* restore registers and return */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size gemver, .-gemver
