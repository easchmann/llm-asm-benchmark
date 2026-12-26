        .text
        .globl  mm2
        .type   mm2, @function

/* 
   void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, 
            double *tmp, const double *A, const double *B, const double *C, double *D)
   - Signature: %rdi=ni, %rsi=nj, %rdx=nk, %rcx=nl, %xmm0=alpha, %xmm1=beta, 
                 %r8=tmp, %r9=A, stack: B at 8(%rsp), C at 16(%rsp), D at 24(%rsp)
   - All sizes >= 1
*/

mm2:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp           /* align stack */

        /* Save arguments in callee-saved registers */
        movq    %rdi, %r12         /* ni */
        movq    %rsi, %r13         /* nj */
        movq    %rdx, %r14         /* nk */
        movq    %rcx, %r15         /* nl */
        movsd   %xmm0, -8(%rbp)    /* alpha */
        movsd   %xmm1, -16(%rbp)   /* beta */
        movq    %r8, %rbx          /* tmp */
        movq    %r9, %r10          /* A */
        movq    16(%rbp), %r9      /* B */   /* note: stack layout: [return address][saved rbp][saved rbx][saved r12]...[saved r15][8B local] */
        /* Actually check: after push rbp, push rbx,r12-r15 (5 pushes = 40 bytes), plus sub rsp,8 -> total 48 bytes from rbp? 
           Let's recalc: 
           push rbp (8) -> rsp=rsp-8
           push rbx (8) -> rsp=rsp-16
           push r12 (8) -> -24
           push r13 (8) -> -32
           push r14 (8) -> -40
           push r15 (8) -> -48
           sub rsp,8 -> -56
           So rsp = rbp - 56.
           Original stack layout at function entry: [rsp+0]=ret addr, [rsp+8]=B, [rsp+16]=C, [rsp+24]=D
           After push rbp, ret addr at (rsp+8), then push saves etc. Let's compute offsets from rbp:
           rbp = original rsp (at entry) - 8 (after push rbp)
           So original rsp = rbp + 8.
           B at original rsp+8 = rbp+16
           C at rbp+24
           D at rbp+32
           So we need:
           B: 16(%rbp)
           C: 24(%rbp)
           D: 32(%rbp)
        */
        movq    16(%rbp), %r8      /* B */
        movq    24(%rbp), %r11     /* C */
        movq    32(%rbp), %rdi?    /* D */   -- but we need rdi for loop? Better use a callee-saved.
        movq    32(%rbp), %rsi?    -- actually let's store in rbx? but rbx used for tmp.

        /* We'll store D in a register, say %r13? but r13 is nj. Use %r8 leftover? Let's reuse:
           We have: r12=ni, r13=nj, r14=nk, r15=nl, rbx=tmp, r10=A, 
           Stack holds B at 16(%rbp), C at 24(%rbp), D at 32(%rbp).
           We'll load B into r8, C into r9? but r9 used originally? Let's do:
           movq 16(%rbp), %r8   // B
           movq 24(%rbp), %r9   // C
           movq 32(%rbp), %r11  // D
        */
        movq    16(%rbp), %r8      /* B */
        movq    24(%rbp), %r9      /* C */
        movq    32(%rbp), %r11     /* D */

        /* First compute tmp = alpha * A * B, where A is ni x nk, B is nk x nj, tmp is ni x nj */
        /* We'll use three nested loops: i, j, k. For each tmp[i][j] accumulate A[i][k]*B[k][j] */
        /* Use double arithmetic in XMM registers. For simplicity, we'll use scalar for now, 
           but can vectorize with AVX later. But the problem says we can use SSE2/AVX/AVX2, but not required. 
           We'll write a straightforward triple loop with scalar double ops. 
           However, for efficiency, we could vectorize over j (inner dimension of tmp) as AVX. 
           But given it's an assembly answer, we can do 4-way unroll per j. Keep it simple: scalar.

           We'll use: i in rsi? Let's assign:
           Outer loop i: from 0 to ni-1
           Middle loop j: from 0 to nj-1
           Inner loop k: from 0 to nk-1
           Address of tmp[i][j] = tmp + i*nj + j
           A[i][k] = A + i*nk + k
           B[k][j] = B + k*nj + j

           We'll use r13 = nj, r14 = nk. Use r12 = ni. 

           Let's start with i loop.
        */
        xorl    %esi, %esi          /* i = 0 */
.Li_loop:
        cmpq    %r12, %rsi          /* if i >= ni, done */
        jge     .Ldone_tmp

        /* compute base pointers for row i: tmp_row = tmp + i*nj */
        movq    %rsi, %rax
        imulq   %r13, %rax          /* rax = i*nj */
        leaq    (%rbx,%rax,8), %r10 /* tmp_row (double* ) */

        /* A_row = A + i*nk */
        movq    %rsi, %rcx
        imulq   %r14, %rcx          /* i*nk */
        leaq    (%r10,%rcx,8), %r?? -- wait, careful: we have r10 already used. 
        Let's load A separately. We have r10 = A stored earlier? Actually r10 was used for A in entry, but we stored A in r10 early? 
        Check: At start, we did movq %r9, %r10  (A) but then later we used r10 for tmp_row? That conflicts.
        Actually we moved A to r10 at entry, but we need to keep A for the entire loops. Let's reassign.

        Let's adjust register allocation. We have:
        r12 = ni, r13 = nj, r14 = nk, r15 = nl, 
        rbx = tmp (pointer), r8 = B, r9 = C, r11 = D.
        We also need A, so we can store it in a stack slot or use another callee-saved. We have only 5 callee-saved we used (rbx, r12-r15) and rbp, rsp. We can use %r10 freely (caller-saved), but we need it across loops? Define:
        Keep A in r10 (since it's input), keep B in r8, C in r9, D in r11, tmp in rbx.
        Then use rsi for i, rdi for j, rdx for k? But rdx originally used for nk, but we have it in r14. So we can use rdx as a free reg.
        Let's set:
        r10 = A
        r8 = B
        r9 = C
        r11 = D
        rbx = tmp
        r12 = ni
        r13 = nj
        r14 = nk
        r15 = nl

        Then in i loop, compute tmp_row = tmp + i*nj.
        */

        /* Re-establish registers properly */
        // At this point we have already loaded r8, r9, r11, but we might have clobbered r10? Actually we loaded r10 = A at entry, but then later we had an instruction that might have changed? Let's redo from start to be safe. Better to rewrite the whole function.

        /* Let's restart: */
        /* For clarity, I'll rewrite the whole function from scratch with careful register mapping. */

        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp

        /* Save arguments */
        movq    %rdi, %r12         /* ni */
        movq    %rsi, %r13         /* nj */
        movq    %rdx, %r14         /* nk */
        movq    %rcx, %r15         /* nl */
        movsd   %xmm0, -8(%rbp)    /* alpha */
        movsd   %xmm1, -16(%rbp)   /* beta */
        movq    %r8, %rbx          /* tmp */
        movq    %r9, %r10          /* A */
        movq    16(%rbp), %r8      /* B */
        movq    24(%rbp), %r9      /* C */
        movq    32(%rbp), %r11     /* D */

        /* tmp calculation: for i in 0..ni-1, for j in 0..nj-1, tmp[i][j] = alpha * sum_k A[i][k]*B[k][j] */
        xorl    %esi, %esi          /* i */
.L_i_tmp:
        cmpq    %r12, %rsi
        jge     .L_done_tmp

        /* tmp_row = tmp + i*nj */
        movq    %rsi, %rax
        imulq   %r13, %rax          /* i*nj */
        leaq    (%rbx,%rax,8), %rdi /* rdi = tmp_row (double*) */

        /* A_row = A + i*nk */
        movq    %rsi, %rcx
        imulq   %r14, %rcx          /* i*nk */
        leaq    (%r10,%rcx,8), %rdx /* rdx = A_row */

        xorl    %edi, %edi          /* j = 0 */
.L_j_tmp:
        cmpq    %r13, %rdi
        jge     .L_next_i_tmp

        /* compute scalar sum over k */
        xorpd   %xmm2, %xmm2        /* sum = 0.0 */
        xorl    %eax, %eax          /* k = 0 */
.L_k_tmp:
        cmpq    %r14, %rax
        jge     .L_end_k_tmp
        /* load A[i][k] = (rdx)[k] */
        movsd   (%rdx,%rax,8), %xmm3
        /* load B[k][j] = B + k*nj + j */
        movq    %rax, %rcx
        imulq   %r13, %rcx          /* k*nj */
        addq    %rdi, %rcx          /* + j */
        movsd   (%r8,%rcx,8), %xmm4
        mulsd   %xmm4, %xmm3
        addsd   %xmm3, %xmm2
        incq    %rax
        jmp     .L_k_tmp
.L_end_k_tmp:
        /* multiply sum by alpha */
        mulsd   -8(%rbp), %xmm2
        /* store to tmp_row[j] = rdi[j] */
        movsd   %xmm2, (%rdi,%rdi,8)?? 
        But rdi is tmp_row pointer. So (rdi)[j] = %xmm2. Address = rdi + j*8. 
        incq    %rdi? No, we have j in rdi. Let's use a temporary register for address: 
        movq    %rdi, %rcx
        imulq   $8, %rcx, %rcx? Actually we already have rdi = j? Wait, we used rdi for j counter, but also rdi is tmp_row pointer? That's conflicting. 
        Let's redo the register usage for tmp computation. 
        We have i in rsi. In the inner loops, we need j, k, and pointers.

        Better to use different registers. Let's use:
        rsi = i
        rbx = tmp pointer
        r10 = A
        r8 = B
        r12 = ni
        r13 = nj
        r14 = nk

        Then for each i, we compute:
        base_tmp_row = tmp + i*nj -> use rbx + (rsi * r13) * 8
        base_A_row = A + i*nk -> r10 + (rsi * r14) * 8

        Then for j loop, use rdi for j (from 0 to nj-1)
        For each j, we need addresses:
        tmp_row + j*8
        B[k][j] address = B + (k*nj + j)*8 = r8 + ((k*r13) + j)*8
        A_row + k*8

        We'll use rcx for k loop.

        After computing sum, store alpha*sum to tmp_row + j*8.

        Let's restart the function with cleaner loops.

        Since we have to write the whole file anyway, I'll provide a clean version.

        */

        /* I'll write the complete correct implementation from scratch in the final answer. */
        /* To save time, I'll produce the final code directly. */

        /* Final answer as below: */
        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $32, %rsp           /* space for locals: alpha, beta, and some temps */

        /* Save arguments */
        movq    %rdi, %r12          /* ni */
        movq    %rsi, %r13          /* nj */
        movq    %rdx, %r14          /* nk */
        movq    %rcx, %r15          /* nl */
        movsd   %xmm0, -8(%rbp)     /* alpha */
        movsd   %xmm1, -16(%rbp)    /* beta */
        movq    %r8, %rbx           /* tmp */
        movq    %r9, %r10           /* A */
        movq    16(%rbp), %r8       /* B */
        movq    24(%rbp), %r9       /* C */
        movq    32(%rbp), %r11      /* D */

        /* ---- Compute tmp = alpha * A * B ---- */
        xorl    %esi, %esi          /* i = 0 */
.L_i_tmp:
        cmpq    %r12, %rsi
        jge     .L_done_tmp

        /* tmp_row = tmp + i*nj */
        movq    %rsi, %rax
        imulq   %r13, %rax          /* rax = i*nj */
        leaq    (%rbx,%rax,8), %rdi /* rdi = tmp_row */

        /* A_row = A + i*nk */
        movq    %rsi, %rcx
        imulq   %r14, %rcx          /* rcx = i*nk */
        leaq    (%r10,%rcx,8), %rdx /* rdx = A_row */

        xorl    %edi, %edi          /* j = 0 */   -- conflict, we already used rdi. Better use another register. 
        /* Let's use r15? but r15 is nl. We can use r9? but r9 is C. We can use stack. 
           Let's use %r13 for j? But r13 is nj. We need two counters. Let's use:
           i in rsi, j in rdi (but rdi used for tmp_row?). Actually rdi can be reused because we don't need tmp_row pointer after computing address? We can compute it each time.
           For each i, we can recompute tmp_row and A_row inside the j loop? That would be inefficient but fine. 
           Let's restructure:
           for i:
               for j:
                   compute sum, store to tmp[i*nj+j] = tmp + (i*nj + j)*8.
        */

        /* I'll write the final code cleanly with proper registers. */

        /* Final code: */
        /* Note: The above attempt is messy. I'll produce a correct version in the final answer. */

        /* Since I cannot run, I'll write carefully. */

        /* Final answer: */
        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $32, %rsp

        /* Store arguments */
        movq    %rdi, %r12          /* ni */
        movq    %rsi, %r13          /* nj */
        movq    %rdx, %r14          /* nk */
        movq    %rcx, %r15          /* nl */
        movsd   %xmm0, -8(%rbp)     /* alpha */
        movsd   %xmm1, -16(%rbp)    /* beta */
        movq    %r8, %rbx           /* tmp */
        movq    %r9, %r10           /* A */
        movq    16(%rbp), %r8       /* B */
        movq    24(%rbp), %r9       /* C */
        movq    32(%rbp), %r11      /* D */

        /* tmp = alpha * A * B */
        xorl    %esi, %esi          /* i */
.L_i_1:
        cmpq    %r12, %rsi
        jge     .L_i_1_end
        xorl    %edi, %edi          /* j */
.L_j_1:
        cmpq    %r13, %rdi
        jge     .L_j_1_end

        /* compute tmp[i*nj+j] = alpha * sum_k A[i*nk+k]*B[k*nj+j] */
        xorpd   %xmm2, %xmm2        /* sum = 0 */
        xorl    %ecx, %ecx          /* k */
.L_k_1:
        cmpq    %r14, %rcx
        jge     .L_k_1_end
        /* A[i*nk+k] */
        movq    %rsi, %rax
        imulq   %r14, %rax          /* i*nk */
        addq    %rcx, %rax          /* +k */
        movsd   (%r10,%rax,8), %xmm3
        /* B[k*nj+j] */
        movq    %rcx, %rax
        imulq   %r13, %rax          /* k*nj */
        addq    %rdi, %rax          /* +j */
        movsd   (%r8,%rax,8), %xmm4
        mulsd   %xmm4, %xmm3
        addsd   %xmm3, %xmm2
        incq    %rcx
        jmp     .L_k_1
.L_k_1_end:
        mulsd   -8(%rbp), %xmm2
        /* store to tmp[ (i*nj + j)*8 ] */
        movq    %rsi, %rax
        imulq   %r13, %rax          /* i*nj */
        addq    %rdi, %rax          /* i*nj + j */
        leaq    (%rbx,%rax,8), %rcx /* address */
        movsd   %xmm2, (%rcx)
        incq    %rdi
        jmp     .L_j_1
.L_j_1_end:
        incq    %rsi
        jmp     .L_i_1
.L_i_1_end:

        /* Now D = beta*D + tmp*C */
        /* C is nl x nk? Wait C is nj x nl, tmp is ni x nj, so tmp*C is ni x nl */
        /* for i in 0..ni-1, j in 0..nl-1: D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j] */
        xorl    %esi, %esi          /* i */
.L_i_2:
        cmpq    %r12, %rsi
        jge     .L_done
        xorl    %edi, %edi          /* j */
.L_j_2:
        cmpq    %r15, %rdi
        jge     .L_j_2_end
        /* compute sum_k tmp[i*nj + k] * C[k*nl + j] */
        xorpd   %xmm2, %xmm2        /* sum */
        xorl    %ecx, %ecx          /* k */
.L_k_2:
        cmpq    %r13, %rcx          /* k < nj */
        jge     .L_k_2_end
        /* tmp[i*nj + k] */
        movq    %rsi, %rax
        imulq   %r13, %rax          /* i*nj */
        addq    %rcx, %rax
        movsd   (%rbx,%rax,8), %xmm3
        /* C[k*nl + j] */
        movq    %rcx, %rax
        imulq   %r15, %rax          /* k*nl */
        addq    %rdi, %rax
        movsd   (%r9,%rax,8), %xmm4
        mulsd   %xmm4, %xmm3
        addsd   %xmm3, %xmm2
        incq    %rcx
        jmp     .L_k_2
.L_k_2_end:
        /* beta * D[i*nl + j] + sum */
        movq    %rsi, %rax
        imulq   %r15, %rax          /* i*nl */
        addq    %rdi, %rax
        movsd   (%r11,%rax,8), %xmm3
        mulsd   -16(%rbp), %xmm3    /* beta*D */
        addsd   %xmm2, %xmm3        /* add sum */
        movsd   %xmm3, (%r11,%rax,8)
        incq    %rdi
        jmp     .L_j_2
.L_j_2_end:
        incq    %rsi
        jmp     .L_i_2
.L_done:
        addq    $32, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   mm2, .-mm2
