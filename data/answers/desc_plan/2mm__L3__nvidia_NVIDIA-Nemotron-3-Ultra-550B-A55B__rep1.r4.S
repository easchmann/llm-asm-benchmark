.code64
.text
.global mm2
.type mm2, @function

mm2:
    /* ---------- Prologue & argument loading ---------- */
    /* Integer args: RDI=ni, RSI=nj, RDX=nk, RCX=nl
     * FP args:      XMM0=alpha, XMM1=beta
     * Pointer args: R8=tmp, R9=A, [RSP+8]=B, [RSP+16]=C, [RSP+24]=D
     */
    movq    8(%rsp), %r10       /* B */
    movq    16(%rsp), %r11      /* C */
    movq    24(%rsp), %rax      /* D */

    pushq   %rbx                /* save callee-saved registers */
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx          /* ni */
    movq    %rsi, %r12          /* nj */
    movq    %rdx, %r13          /* nk */
    movq    %rcx, %r14          /* nl */
    movq    %rax, %r15          /* D_base */

    subq    $32, %rsp           /* space for tmp_base, B_base, C_base */
    movq    %r8, (%rsp)         /* tmp_base */
    movq    %r10, 8(%rsp)       /* B_base */
    movq    %r11, 16(%rsp)      /* C_base */

    /* Broadcast alpha and beta to YMM registers */
    vbroadcastsd  %xmm0, %ymm0  /* alpha */
    vbroadcastsd  %xmm1, %ymm1  /* beta */

    /* Precompute strides for phase 1 */
    movq    %r12, %r10          /* nj */
    shlq    $3, %r10            /* r10 = stride_tmp = stride_B = nj*8 */
    movq    %r13, %r11          /* nk */
    shlq    $3, %r11            /* r11 = stride_A = nk*8 */

    /* ---------- Phase 1a: Zero tmp (ni x nj) ---------- */
    vxorpd  %ymm2, %ymm2, %ymm2 /* zero vector */
    movq    0(%rsp), %rax       /* row_tmp_ptr = tmp_base */
    movq    $0, %rdi            /* i = 0 */
.L_zero_i:
    movq    %r12, %rcx          /* nj */
    shrq    $2, %rcx            /* nj4 = nj/4 */
    testq   %rcx, %rcx
    jz      .L_zero_rem
    movq    %rax, %rdx          /* ptr = row_tmp_ptr */
.L_zero_vec:
    vmovupd %ymm2, (%rdx)
    addq    $32, %rdx
    decq    %rcx
    jnz     .L_zero_vec
.L_zero_rem:
    movq    %r12, %rcx
    andq    $3, %rcx            /* nj % 4 */
    testq   %rcx, %rcx
    jz      .L_zero_next_i
    /* rdx already points to remainder start */
.L_zero_scalar:
    vmovsd  %xmm2, (%rdx)
    addq    $8, %rdx
    decq    %rcx
    jnz     .L_zero_scalar
.L_zero_next_i:
    addq    %r10, %rax          /* row_tmp_ptr += stride_tmp */
    incq    %rdi
    cmpq    %rbx, %rdi
    jl      .L_zero_i

    /* ---------- Phase 1b: tmp = A * B ---------- */
    /* Registers:
     * %r9  = A_base, 8(%rsp) = B_base, (%rsp) = tmp_base
     * %r10 = stride_tmp (=stride_B), %r11 = stride_A
     * %rbx = ni, %r12 = nj, %r13 = nk
     * %rbp = row_tmp_ptr (callee-saved)
     * %rax = row_A_ptr, %rdi = i, %rsi = k, %rcx = j_vec, %rdx = row_B_ptr
     * %r8,%r9 used as running pointers in j_vec loop
     */
    movq    %r9, %rax           /* row_A_ptr = A_base */
    movq    0(%rsp), %rbp       /* row_tmp_ptr = tmp_base */
    movq    $0, %rdi            /* i = 0 */
.L_ab_i:
    /* row_A_ptr and row_tmp_ptr set for this i */
    movq    8(%rsp), %rdx       /* row_B_ptr = B_base */
    movq    $0, %rsi            /* k = 0 */
.L_ab_k:
    /* Load A[i,k] and broadcast */
    movsd   (%rax,%rsi,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    /* Vectorized j loop */
    movq    %r12, %rcx
    shrq    $2, %rcx            /* nj4 */
    testq   %rcx, %rcx
    jz      .L_ab_rem
    movq    %rdx, %r8           /* %r8 = running B pointer */
    movq    %rbp, %r9           /* %r9 = running tmp pointer */
.L_ab_j_vec:
    vmovupd (%r8), %ymm3        /* B vector */
    vmovupd (%r9), %ymm4        /* tmp vector */
    vmulpd  %ymm3, %ymm2, %ymm3 /* B * a_ik */
    vaddpd  %ymm4, %ymm3, %ymm4 /* tmp += ... */
    vmovupd %ymm4, (%r9)        /* store tmp */
    addq    $32, %r8
    addq    $32, %r9
    decq    %rcx
    jnz     .L_ab_j_vec

    /* Remainder j loop */
.L_ab_rem:
    movq    %r12, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .L_ab_next_k
    /* %r8, %r9 already at remainder start */
.L_ab_scalar:
    movsd   (%r8), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   (%r9), %xmm3
    movsd   %xmm3, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    decq    %rcx
    jnz     .L_ab_scalar

.L_ab_next_k:
    addq    %r10, %rdx          /* row_B_ptr += stride_B */
    incq    %rsi
    cmpq    %r13, %rsi
    jl      .L_ab_k

.L_ab_next_i:
    addq    %r11, %rax          /* row_A_ptr += stride_A */
    addq    %r10, %rbp          /* row_tmp_ptr += stride_tmp */
    incq    %rdi
    cmpq    %rbx, %rdi
    jl      .L_ab_i

    /* ---------- Phase 2: D = beta*D + alpha*(tmp*C) ---------- */
    /* Registers setup:
     * %rbx = ni, %r12 = nj, %r14 = nl, %r15 = D_base
     * (%rsp) = tmp_base, 16(%rsp) = C_base
     * %ymm0 = alpha, %ymm1 = beta
     * Compute strides:
     */
    movq    16(%rsp), %r13      /* %r13 = C_base */
    movq    (%rsp), %r11        /* %r11 = tmp_base */
    movq    %r14, %r10          /* nl */
    shlq    $3, %r10            /* %r10 = stride_C = stride_D = nl*8 */
    movq    %r12, %r9
    shlq    $3, %r9             /* %r9 = stride_tmp = nj*8 */

    /* Compute nl4 and rem */
    movq    %r14, %r8           /* nl */
    shrq    $2, %r8             /* %r8 = nl4 */
    movq    %r14, %r14          /* keep nl in %r14? Actually we need rem. */
    andq    $3, %r14            /* %r14 = rem = nl % 4 */
    /* Now %r8 = nl4, %r14 = rem. We'll compute nl4*32 into a register for bound. */
    movq    %r8, %r15           /* %r15 = nl4 */
    shlq    $5, %r15            /* %r15 = nl4 * 32 */

    /* Initialize row pointers for i=0 */
    movq    %r11, %rdx          /* row_tmp_ptr = tmp_base */
    movq    %r15, %rax          /* %rax = D_base? Wait, D_base is in %r15 originally? We saved D_base in %r15 from prologue, but we just overwrote %r15 with nl4*32. We need D_base. We have D_base in stack? No, we saved D_base in %r15 (callee-saved) but we pushed %r15. The value is on stack. We can reload it. But we have %r15 free now? Actually we used %r15 for D_base in prologue, but we haven't restored it. We can keep D_base in a register. Let's reload D_base from the stack where we saved it? We didn't save D_base on stack except in %r15 register which we pushed. The pushed %r15 is on stack at some offset. Better to keep D_base in a register that we don't clobber. We have %r11 used for tmp_base, %r13 for C_base, %r10 for stride_C, %r9 for stride_tmp, %r8 for nl4, %r14 for rem, %r15 for nl4*32. We need D_base. We can use %rbp? But %rbp is callee-saved and we pushed it. We can use %rbp as row_D_ptr. Let's reload D_base from the stack slot where we pushed %r15? That's messy. Instead, let's not overwrite %r15 until we have saved D_base elsewhere. We have free register %rsi? Not really. Let's restructure: keep D_base in %r15 and use another register for nl4*32. We have %r8 for nl4, we can compute nl4*32 on the fly in the loop condition by comparing index. Use index counter instead of byte offset. Let's change vector loop to use index counter (0..nl4-1) and compute byte offset as index*32 using lea with scale 8? Scale 32 not allowed. We can keep byte offset in a register and increment by 32. The bound is nl4*32. We can keep nl4*32 in %r15, but we need D_base. We can move D_base to another register, say %r11? But %r11 is tmp_base. We can swap: keep D_base in %r11 and tmp_base in %r15? Let's reassign cleanly.

    We have callee-saved registers: %rbx (ni), %r12 (nj), %r13 (nk), %r14 (nl), %r15 (D_base). We pushed them all. We can use them as we like after saving. We also have %rbp saved. We can use %rbp as scratch.

    Let's redo phase 2 register assignment from this point with clear comments.

    We'll keep:
    %rbx = ni
    %r12 = nj
    %r14 = nl
    %r15 = D_base
    %r13 = C_base (load from stack)
    %r11 = tmp_base (load from stack)
    %r10 = stride_C = stride_D
    %r9  = stride_tmp
    %r8  = nl4
    %r14 = rem (but %r14 is nl, we can overwrite after computing nl4 and rem)
    %rax = row_D_ptr
    %rdx = row_tmp_ptr
    %rcx = l_vec_offset (byte offset)
    %rsi = C_row_ptr (running)
    %rbp = tmp_ptr (running)
    %rdi = i counter

    We need a register for nl4*32 bound. We can use %r8 for nl4, and compute bound = nl4*32 into %r15? But %r15 is D_base. We can store D_base in %rax initially, then compute row_D_ptr = D_base + i*stride_D. We don't need D_base after that. So we can move D_base to %rax, then use %r15 for nl4*32. But we need D_base for each i iteration to compute row_D_ptr. We can keep D_base in a register that persists across i loop, say %r13? But %r13 is C_base. We can keep D_base in %r15 and compute nl4*32 into %r8? But %r8 is nl4. We can compute nl4*32 into %r14 (rem) after we have rem? We need rem for remainder loop. We can keep rem in %r9? But %r9 is stride_tmp. We have many registers. Let's just compute nl4*32 into %r15 and save D_base in another register. We have %r11 (tmp_base) and %r13 (C_base). We can use %r11 for D_base? But we need tmp_base for row_tmp_ptr. We can keep tmp_base in %r13 and C_base in %r11? Let's just use %rbp for D_base? %rbp is callee-saved, we pushed it. We can use %rbp as D_base. Then %r15 free for nl4*32.

    Let's do:
    %rbp = D_base (loaded from stack? Actually we have D_base in %r15 from prologue. We can move %r15 to %rbp, then use %r15 for nl4*32.)
    But we pushed %rbp, so it's on stack. We can pop it? No, we must restore at end. We can just use %rbp as a scratch register and restore later. Since we pushed %rbp, we can use it freely.

    Let's reorganize phase 2 start:

    /* Load saved pointers */
    movq    16(%rsp), %r13      /* C_base */
    movq    (%rsp), %r11        /* tmp_base */
    /* D_base is in %r15 (from prologue). Keep it there. */
    /* Compute strides */
    movq    %r14, %r10          /* nl */
    shlq    $3, %r10            /* stride_C = stride_D */
    movq    %r12, %r9
    shlq    $3, %r9             /* stride_tmp */

    /* Compute nl4 and rem */
    movq    %r14, %r8           /* nl */
    shrq    $2, %r8             /* nl4 */
    movq    %r14, %r14
    andq    $3, %r14            /* rem */
    /* Compute nl4*32 into %r15 (overwrite D_base? No, we need D_base. Use %r15 for nl4*32 and move D_base to %rbp) */
    movq    %r15, %rbp          /* %rbp = D_base */
    movq    %r8, %r15
    shlq    $5, %r15            /* %r15 = nl4 * 32 */

    /* Initialize row pointers for i=0 */
    movq    %rbp, %rax          /* row_D_ptr = D_base */
    movq    %r11, %rdx          /* row_tmp_ptr = tmp_base */
    movq    $0, %rdi            /* i = 0 */

    Then in the i loop, we update row_D_ptr and row_tmp_ptr by adding strides.

    This works. Let's implement this corrected version.

    We'll rewrite from Phase 2 label with this register assignment.

    Also fix the remainder loop addressing: use %rcx as l_vec_offset, %r15 as nl4*32 bound. For remainder, compute rem_D_base = row_D_ptr + nl4*32 = %rax + %r15. Store in %rcx? Then for each l_rem, D_addr = rem_D_base + l_rem*8. Use %r14 as l_rem counter. Compute with lea (%rcx, %r14, 8), %rsi (scratch). Similarly for C: rem_C_base = C_base + nl4*32. We have C_base in %r13. Compute rem_C_base = %r13 + %r15. Store in %r11? But %r11 is tmp_base. We can use %r11 for rem_C_base. Then C_addr = rem_C_base + l_rem*8.

    Let's write the complete corrected code.
