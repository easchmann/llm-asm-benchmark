.section .text
.globl mm2
.type mm2, @function
mm2:
    /* ============================================================
     * Prologue: save callee-saved registers and set up stack frame
     * ============================================================ */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    /* After 6 pushes, rsp is 16-byte aligned.
     * Stack arguments (B, C, D) are now at:
     *   B: [rsp + 56]
     *   C: [rsp + 64]
     *   D: [rsp + 72] */

    /* ============================================================
     * Load arguments into registers
     * ============================================================ */
    /* rdi = ni, rsi = nj, rdx = nk, rcx = nl (already in place) */
    /* xmm0 = alpha, xmm1 = beta (already in place) */
    /* r8 = tmp, r9 = A (already in place) */

    /* Load B, C, D from stack */
    movq    56(%rsp), %r10        /* r10 = B base */
    movq    64(%rsp), %r11        /* r11 = C base (will reload before 2nd loop) */
    movq    72(%rsp), %r12        /* r12 = D base */

    /* Compute strides in bytes */
    leaq    (%rsi,%rsi,1), %r13   /* r13 = nj * 2 */
    shlq    $2, %r13              /* r13 = nj * 8 = stride_nj */
    leaq    (%rdx,%rdx,1), %rax   /* rax = nk * 2 */
    shlq    $2, %rax              /* rax = nk * 8 = stride_nk */
    movq    %rax, %r11            /* r11 = stride_nk (reuse r11) */

    /* Vector loop limits (multiples of 4) */
    movq    %rsi, %r14            /* r14 = nj */
    andq    $-4, %r14             /* r14 = nj_vec = nj & ~3 */

    /* Broadcast alpha to ymm0 (4 doubles) */
    vbroadcastsd  %xmm0, %ymm0    /* ymm0 = [alpha, alpha, alpha, alpha] */

    /* Zero vector for clearing tmp */
    vxorpd  %ymm5, %ymm5, %ymm5   /* ymm5 = 0 */

    /* ============================================================
     * First loop nest: tmp = alpha * A * B
     * tmp[i*nj + j] = sum_k alpha * A[i*nk + k] * B[k*nj + j]
     * ============================================================ */
    xorq    %rbx, %rbx            /* i = 0 */
    movq    %r8, %r15             /* r15 = tmp_row_ptr = tmp */
    movq    %r9, %rax             /* rax = A_row_ptr = A */

.outer_i_loop:
    /* Zero tmp row: tmp[i*nj : i*nj+nj-1] = 0 */
    xorq    %rdx, %rdx            /* j = 0 */
.zero_vec_loop:
    cmpq    %r14, %rdx
    jge     .zero_tail_loop
    vmovupd %ymm5, (%r15,%rdx,8)  /* store 4 zeros */
    addq    $4, %rdx
    jmp     .zero_vec_loop
.zero_tail_loop:
    cmpq    %rsi, %rdx
    jge     .zero_done
    vmovupd %xmm5, (%r15,%rdx,8)  /* store 1 zero (xmm5 is zero) */
    addq    $1, %rdx
    jmp     .zero_tail_loop
.zero_done:

    /* Middle loop over k */
    xorq    %r12, %r12            /* k = 0 */
    movq    %r10, %rbp            /* rbp = B_row_ptr = B */

.middle_k_loop:
    cmpq    %rdx, %r12            /* compare k with nk (rdx still holds nk?) */
    /* Wait: rdx was used as j counter, nk is in original rdx but we overwrote it.
     * Need to preserve nk. Let's use rcx for nl, but nk is in rdx originally.
     * We should have saved nk. Let me fix: use a callee-saved register for nk.
     * Actually, rdx is caller-saved, but we can use r13 for stride_nj, r14 for nj_vec,
     * r15 for tmp_row_ptr. We have rbx for i, r12 for k. We need nk limit.
     * Let's move nk to r13? No, r13 is stride_nj. Use rbp? rbp is B_row_ptr.
     * Better: save nk in a register before zeroing loop. Let's use rdx for nk limit
     * by not overwriting it in zeroing loop. Use another register for j counter. */

    /* Fix: Use rdx for nk limit (preserve it). Use rcx for j counter in zeroing.
     * But rcx holds nl. nl not used in first loop. So we can use rcx as j counter.
     * Let's restart register assignment mentally. */

    /* Actually, let me rewrite with correct register usage from the start.
     * I'll write the complete correct code below. */

    /* The above was a draft. Let me write the final correct version. */

    /* We'll jump to the actual implementation label */
    jmp     .mm2_impl

/* ============================================================
 * Actual implementation starts here with correct registers
 * ============================================================ */
.mm2_impl:
    /* Prologue already done, registers already loaded up to stride_nk */

    /* Re-do register setup correctly */
    /* rdi=ni, rsi=nj, rdx=nk, rcx=nl */
    /* xmm0=alpha, xmm1=beta */
    /* r8=tmp, r9=A */
    /* r10=B, r11=C, r12=D (from stack) */

    /* Compute strides */
    movq    %rsi, %r13
    shlq    $3, %r13              /* r13 = nj * 8 = stride_nj */
    movq    %rdx, %r14
    shlq    $3, %r14              /* r14 = nk * 8 = stride_nk */
    movq    %rcx, %r15
    shlq    $3, %r15              /* r15 = nl * 8 = stride_nl */

    /* Vector limits */
    movq    %rsi, %rbp
    andq    $-4, %rbp             /* rbp = nj_vec */
    movq    %rcx, %r11
    andq    $-4, %r11             /* r11 = nl_vec */

    /* Save nk in rbx? rbx is callee-saved, use for i loop.
     * Let's use: rbx = i, r12 = k (first loop), r12 = k (second loop)
     * r13 = stride_nj, r14 = stride_nk, r15 = stride_nl
     * rbp = nj_vec, r11 = nl_vec
     * r8 = tmp base, r9 = A base, r10 = B base
     * rdi = ni, rsi = nj, rdx = nk, rcx = nl
     * Need C base: it's at [rsp+64], reload later.
     * D base: in r12 initially, but r12 used for k. Save D base in rax? */

    /* Broadcast alpha and beta */
    vbroadcastsd  %xmm0, %ymm0    /* ymm0 = alpha * 4 */
    vbroadcastsd  %xmm1, %ymm1    /* ymm1 = beta * 4 */
    vxorpd  %ymm2, %ymm2, %ymm2   /* ymm2 = zero (for zeroing) */

    /* Save D base in rax (will use as D_row_ptr in second loop) */
    movq    %r12, %rax            /* rax = D base */

    /* Outer loop i = 0..ni-1 */
    xorq    %rbx, %rbx            /* i = 0 */

.loop_i_1:
    cmpq    %rdi, %rbx
    jge     .loop_i_1_done

    /* tmp_row_ptr = tmp + i * stride_nj */
    leaq    (%r8,%rbx,8), %r12    /* r12 = tmp + i*nj (in elements) */
    /* Wait: rbx is i, but stride_nj is in bytes. Need i * stride_nj.
     * Better: maintain row pointers incrementally. */

    /* Let's use incremental pointers:
     * tmp_row_ptr in r12, A_row_ptr in r13? No r13 is stride_nj.
     * Use r12 for tmp_row_ptr, r13 for A_row_ptr, r14 for stride_nk, r15 for stride_nl.
     * But r13, r14, r15 are strides. Need row pointers in other regs.
     * Available: rax (D base), rbx (i), rcx (nl), rdi (ni), rsi (nj), rdx (nk)
     * r8 (tmp), r9 (A), r10 (B), r11 (nl_vec), rbp (nj_vec)
     * r12, r13, r14, r15 are free for row pointers and strides.
     * Let's assign:
     *   r12 = tmp_row_ptr
     *   r13 = A_row_ptr
     *   r14 = stride_nj (bytes)
     *   r15 = stride_nk (bytes)
     *   Need stride_nl and D_row_ptr and C base.
     *   r11 = nl_vec, rbp = nj_vec
     *   rax = D base, rcx = nl, rdx = nk, rsi = nj, rdi = ni, rbx = i
     *   r8 = tmp base, r9 = A base, r10 = B base
     *   C base at [rsp+64]
     *   For second loop: need C_row_ptr, D_row_ptr, tmp_row_ptr
     *   Can reuse r12, r13, etc. */

    /* This is getting messy. Let me follow the original plan's register assignment exactly. */

    /* Original plan:
     * rbx = i
     * r12 = k (first loop), then k (second loop)
     * r13 = stride_nj
     * r14 = nj_vec (first loop), stride_nl (second loop)
     * r15 = tmp_row_ptr
     * rax = A_row_ptr (first loop), D_row_ptr (second loop)
     * rbp = B_row_ptr (first loop), C_row_ptr (second loop)
     * r8 = tmp base
     * r9 = A base
     * r10 = B base
     * r11 = stride_nk (first loop), C base (second loop, reloaded)
     * rdi = ni, rsi = nj, rdx = nk, rcx = nl
     * xmm0 = alpha, xmm1 = beta
     * ymm0 = alpha broadcast, ymm1 = beta broadcast
     * ymm2 = alpha*A_ik broadcast / tmp_val broadcast
     * ymm3 = B vector / C vector
     * ymm4 = tmp vector / D vector
     * ymm5 = zero vector */

    /* Let's implement exactly that. We need to re-establish registers after prologue. */

    /* After prologue and loading B,C,D from stack:
     * r10 = B, r11 = C, r12 = D */

    /* Compute strides: */
    /* r13 = stride_nj = nj*8 */
    /* r11 = stride_nk = nk*8 (reuse r11, C base will be reloaded from stack later) */
    /* r14 = nj_vec = nj & ~3 */
    /* Broadcast alpha to ymm0 */
    /* Zero vector ymm5 */

    /* Then first loop... */

    /* I'll write the complete code now with correct labels and flow. */

    /* ============================================================
     * RESET: Write clean implementation following the plan
     * ============================================================ */

    /* Prologue already executed, stack frame set up.
     * Registers at this point (after pushes):
     *   rdi=ni, rsi=nj, rdx=nk, rcx=nl
     *   xmm0=alpha, xmm1=beta
     *   r8=tmp, r9=A
     *   Stack: [rsp+56]=B, [rsp+64]=C, [rsp+72]=D */

    /* Load B, C, D */
    movq    56(%rsp), %r10        /* r10 = B */
    movq    64(%rsp), %r11        /* r11 = C (temporary, will become stride_nk) */
    movq    72(%rsp), %r12        /* r12 = D (temporary, not used in first loop) */

    /* Compute strides */
    movq    %rsi, %r13            /* r13 = nj */
    shlq    $3, %r13              /* r13 = nj * 8 = stride_nj */
    movq    %rdx, %r11            /* r11 = nk */
    shlq    $3, %r11              /* r11 = nk * 8 = stride_nk */

    /* Vector limit for nj */
    movq    %rsi, %r14            /* r14 = nj */
    andq    $-4, %r14             /* r14 = nj_vec */

    /* Broadcast alpha */
    vbroadcastsd  %xmm0, %ymm0    /* ymm0 = [alpha, alpha, alpha, alpha] */

    /* Zero vector */
    vxorpd  %ymm5, %ymm5, %ymm5   /* ymm5 = 0 */

    /* Initialize row pointers */
    xorq    %rbx, %rbx            /* i = 0 */
    movq    %r8, %r15             /* r15 = tmp_row_ptr = tmp */
    movq    %r9, %rax             /* rax = A_row_ptr = A */

    /* ============================================================
     * First loop nest: tmp = alpha * A * B
     * ============================================================ */
.loop_i_1:
    cmpq    %rdi, %rbx            /* i < ni? */
    jge     .loop_i_1_done

    /* Zero tmp row: tmp_row_ptr[0..nj-1] = 0 */
    xorq    %rdx, %rdx            /* j = 0 (use rdx as j counter) */
.zero_vec_1:
    cmpq    %r14, %rdx            /* j < nj_vec? */
    jge     .zero_tail_1
    vmovupd %ymm5, (%r15,%rdx,8)  /* store 4 zeros */
    addq    $4, %rdx
    jmp     .zero_vec_1
.zero_tail_1:
    cmpq    %rsi, %rdx            /* j < nj? */
    jge     .zero_done_1
    vmovupd %xmm5, (%r15,%rdx,8)  /* store 1 zero */
    addq    $1, %rdx
    jmp     .zero_tail_1
.zero_done_1:

    /* Middle loop over k */
    xorq    %r12, %r12            /* k = 0 */
    movq    %r10, %rbp            /* rbp = B_row_ptr = B */

.loop_k_1:
    cmpq    %rdx, %r12            /* Wait: rdx was used as j counter, now holds nj.
     * But nk is in original rdx, which we overwrote.
     * We need nk limit. We have stride_nk in r11, but not nk count.
     * We must preserve nk. Let's save nk in a register before zeroing.
     * Use rcx? rcx holds nl. nl not used in first loop.
     * Before zeroing, move nk to rcx? But rcx is nl.
     * Better: save nk in rdx before using rdx as j counter? No, rdx is nk originally.
     * We used rdx as j counter in zeroing. We lost nk.
     * Fix: Use a different register for j counter in zeroing. Use rsi? rsi is nj.
     * Use a callee-saved register? We have rbx, rbp, r12-r15.
     * rbp is B_row_ptr, r12 is k, r13 stride_nj, r14 nj_vec, r15 tmp_row_ptr.
     * We can use r8? r8 is tmp base. r9 is A base. r10 is B base.
     * We need a register for j counter. Let's use rdx for nk limit, and use rcx for j counter.
     * But rcx is nl. We can overwrite rcx in first loop since nl not used.
     * So: before zeroing, save nk in rdx? rdx IS nk. Don't overwrite rdx.
     * Use rcx as j counter in zeroing loop. */

    /* Let's fix: in zeroing loop, use rcx as j counter. */

    /* We'll restart the zeroing loop with correct register. */

    /* Actually, let's just write the whole thing correctly from the beginning.
     * I'll use the following register allocation consistently: */

    /* Registers throughout FIRST LOOP:
     * rbx = i (0..ni-1)
     * r12 = k (0..nk-1)
     * r13 = stride_nj (bytes)
     * r14 = nj_vec (elements, multiple of 4)
     * r15 = tmp_row_ptr (bytes)
     * rax = A_row_ptr (bytes)
     * rbp = B_row_ptr (bytes)
     * r8  = tmp base (constant)
     * r9  = A base (constant)
     * r10 = B base (constant)
     * r11 = stride_nk (bytes)
     * rdi = ni
     * rsi = nj
     * rdx = nk  (PRESERVE THIS - do not overwrite)
     * rcx = nl  (can be used as scratch in first loop)
     * xmm0 = alpha
     * ymm0 = alpha broadcast
     * ymm5 = zero */

    /* So in zeroing loop, use rcx as j counter. */

    /* Let me rewrite the zeroing section: */

    /* Zero tmp row */
    xorq    %rcx, %rcx            /* j = 0 (use rcx as counter) */
.zero_vec_1:
    cmpq    %r14, %rcx            /* j < nj_vec? */
    jge     .zero_tail_1
    vmovupd %ymm5, (%r15,%rcx,8)
    addq    $4, %rcx
    jmp     .zero_vec_1
.zero_tail_1:
    cmpq    %rsi, %rcx            /* j < nj? */
    jge     .zero_done_1
    vmovupd %xmm5, (%r15,%rcx,8)
    addq    $1, %rcx
    jmp     .zero_tail_1
.zero_done_1:

    /* Middle loop k */
    xorq    %r12, %r12            /* k = 0 */
    movq    %r10, %rbp            /* rbp = B_row_ptr = B */

.loop_k_1:
    cmpq    %rdx, %r12            /* k < nk? (rdx = nk preserved) */
    jge     .loop_k_1_done

    /* Load A[i*nk + k] */
    vmovsd  (%rax,%r12,8), %xmm2      /* xmm2 = A_ik */
    vmulsd  %xmm0, %xmm2, %xmm2       /* xmm2 = alpha * A_ik */
    vbroadcastsd  %xmm2, %ymm2        /* ymm2 = [tmp_val, tmp_val, tmp_val, tmp_val] */

    /* Inner loop j vectorized */
    xorq    %rcx, %rcx            /* j = 0 */
.loop_j_vec_1:
    cmpq    %r14, %rcx            /* j < nj_vec? */
    jge     .loop_j_tail_1
    vmovupd (%rbp,%rcx,8), %ymm3      /* ymm3 = B[k*nj + j : j+3] */
    vfmadd231pd %ymm2, %ymm3, %ymm4   /* ymm4 = tmp[j:j+3] + tmp_val * B[j:j+3] */
    /* Wait: need to load current tmp value into ymm4 first.
     * vfmadd231pd does dst = dst + src1 * src2.
     * So we need ymm4 = current tmp, then vfmadd231pd ymm4, ymm2, ymm3 -> ymm4 = tmp + tmp_val*B.
     * Then store ymm4.
     * But we can do: load tmp -> ymm4, fma, store.
     * Or use vfmadd231pd with memory operand? vfmadd231pd ymm4, ymm2, [mem] loads mem into src2.
     * Better: vmovupd (%r15,%rcx,8), %ymm4; vfmadd231pd %ymm2, %ymm3, %ymm4; vmovupd %ymm4, (%r15,%rcx,8)
     * But we already loaded B into ymm3. Let's do:
     * vmovupd (%r15,%rcx,8), %ymm4
     * vfmadd231pd %ymm2, %ymm3, %ymm4
     * vmovupd %ymm4, (%r15,%rcx,8)
     * This is 3 instructions. Can we do 2? vfmadd231pd %ymm2, (%rbp,%rcx,8), %ymm4? No, that would be ymm4 = ymm4 + ymm2 * mem, but ymm4 not loaded.
     * So need load tmp first. */

    vmovupd (%r15,%rcx,8), %ymm4      /* load tmp[j:j+3] */
    vfmadd231pd %ymm2, %ymm3, %ymm4   /* ymm4 += tmp_val * B[j:j+3] */
    vmovupd %ymm4, (%r15,%rcx,8)      /* store back */
    addq    $4, %rcx
    jmp     .loop_j_vec_1

.loop_j_tail_1:
    cmpq    %rsi, %rcx            /* j < nj? */
    jge     .loop_j_tail_1_done
    /* Scalar: tmp[j] += tmp_val * B[k*nj + j] */
    vmovsd  (%r15,%rcx,8), %xmm4      /* load tmp[j] */
    vfmadd231sd %xmm2, (%rbp,%rcx,8), %xmm4  /* xmm4 += xmm2 * B[j] */
    vmovsd  %xmm4, (%r15,%rcx,8)      /* store tmp[j] */
    addq    $1, %rcx
    jmp     .loop_j_tail_1
.loop_j_tail_1_done:

    /* Next k */
    addq    $1, %r12
    addq    %r13, %rbp            /* B_row_ptr += stride_nj */
    jmp     .loop_k_1

.loop_k_1_done:

    /* Next i */
    addq    $1, %rbx
    addq    %r13, %r15            /* tmp_row_ptr += stride_nj */
    addq    %r11, %rax            /* A_row_ptr += stride_nk */
    jmp     .loop_i_1

.loop_i_1_done:

    /* ============================================================
     * Second loop nest: D = beta * D + tmp * C
     * ============================================================ */

    /* Reload C base from stack (r11 was stride_nk, now reuse for C base) */
    movq    64(%rsp), %r11        /* r11 = C base */

    /* D base is in r12? No, r12 was used for k. D base was loaded into r12 at start but overwritten.
     * We saved D base in rax? No, rax is A_row_ptr.
     * We need D base. It's at [rsp+72]. Load it. */
    movq    72(%rsp), %rax        /* rax = D base (will use as D_row_ptr) */

    /* Compute stride_nl = nl * 8 */
    movq    %rcx, %r14            /* rcx = nl */
    shlq    $3, %r14              /* r14 = nl * 8 = stride_nl */

    /* Vector limit for nl */
    movq    %rcx, %r10            /* r10 = nl */
    andq    $-4, %r10             /* r10 = nl_vec */

    /* Broadcast beta to ymm1 */
    vbroadcastsd  %xmm1, %ymm1    /* ymm1 = [beta, beta, beta, beta] */

    /* Outer loop i */
    xorq    %rbx, %rbx            /* i = 0 */
    movq    %r8, %r15             /* r15 = tmp_row_ptr = tmp */

.loop_i_2:
    cmpq    %rdi, %rbx            /* i < ni? */
    jge     .loop_i_2_done

    /* D_row_ptr = D + i * stride_nl = rax + i*stride_nl
     * But we maintain incrementally: rax is D_row_ptr, updated each iteration.
     * tmp_row_ptr = r15 */

    /* Scale D row by beta: D[i*nl : i*nl+nl-1] *= beta */
    xorq    %rcx, %rcx            /* j = 0 */
.scale_vec_2:
    cmpq    %r10, %rcx            /* j < nl_vec? */
    jge     .scale_tail_2
    vmovupd (%rax,%rcx,8), %ymm2      /* load D[j:j+3] */
    vmulpd  %ymm1, %ymm2, %ymm2       /* ymm2 *= beta */
    vmovupd %ymm2, (%rax,%rcx,8)      /* store back */
    addq    $4, %rcx
    jmp     .scale_vec_2
.scale_tail_2:
    cmpq    %rcx, %rcx            /* wait, compare j with nl. nl is in original rcx but we overwrote rcx.
     * We have nl in r14/8? r14 is stride_nl (bytes). nl elements = r14/8.
     * We saved nl in r10? r10 is nl_vec. Original nl is lost.
     * Need nl limit. We have rcx = nl originally, but used as j counter.
     * Before scaling, move nl to a register. Use rdx? rdx = nk (unused in second loop).
     * Or use rsi? rsi = nj.
     * Let's save nl in rdx before scaling loop. */
    /* Fix: before scaling, movq %rcx, %rdx (but rcx is nl). But we use rcx as j counter.
     * Better: use rdx as nl limit (since nk not used). */

    /* Let's fix: at start of second loop, move nl to rdx. */

    /* We'll restart second loop with correct register usage. */

    /* ============================================================
     * Second loop nest - corrected register usage
     * ============================================================ */

    /* Registers for SECOND LOOP:
     * rbx = i (0..ni-1)
     * r12 = k (0..nj-1)
     * r13 = stride_nj (bytes) - still valid
     * r14 = stride_nl (bytes)
     * r15 = tmp_row_ptr (bytes)
     * rax = D_row_ptr (bytes)
     * rbp = C_row_ptr (bytes)
     * r8  = tmp base
     * r9  = A base (unused)
     * r10 = nl_vec (elements)
     * r11 = C base
     * rdi = ni
     * rsi = nj
     * rdx = nl (limit) - reuse rdx
     * rcx = scratch (j counter)
     * xmm1 = beta
     * ymm1 = beta broadcast
     * ymm2 = tmp_val broadcast
     * ymm3 = C vector
     * ymm4 = D vector */

    /* Set up */
    movq    64(%rsp), %r11        /* r11 = C base */
    movq    72(%rsp), %rax        /* rax = D base */
    movq    %rcx, %r14            /* rcx = nl */
    shlq    $3, %r14              /* r14 = stride_nl */
    movq    %rcx, %rdx            /* rdx = nl (limit) */
    movq    %rcx, %r10
    andq    $-4, %r10             /* r10 = nl_vec */
    vbroadcastsd  %xmm1, %ymm1    /* ymm1 = beta broadcast */

    xorq    %rbx, %rbx            /* i = 0 */
    movq    %r8, %r15             /* r15 = tmp_row_ptr = tmp */

.loop_i_2:
    cmpq    %rdi, %rbx
    jge     .loop_i_2_done

    /* Scale D row by beta */
    xorq    %rcx, %rcx            /* j = 0 */
.scale_vec_2:
    cmpq    %r10, %rcx            /* j < nl_vec? */
    jge     .scale_tail_2
    vmovupd (%rax,%rcx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rax,%rcx,8)
    addq    $4, %rcx
    jmp     .scale_vec_2
.scale_tail_2:
    cmpq    %rdx, %rcx            /* j < nl? (rdx = nl) */
    jge     .scale_done_2
    vmovsd  (%rax,%rcx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rax,%rcx,8)
    addq    $1, %rcx
    jmp     .scale_tail_2
.scale_done_2:

    /* Middle loop k = 0..nj-1 */
    xorq    %r12, %r12            /* k = 0 */
    movq    %r11, %rbp            /* rbp = C_row_ptr = C */

.loop_k_2:
    cmpq    %rsi, %r12            /* k < nj? (rsi = nj) */
    jge     .loop_k_2_done

    /* Load tmp[i*nj + k] */
    vmovsd  (%r15,%r12,8), %xmm2      /* xmm2 = tmp_val */
    vbroadcastsd  %xmm2, %ymm2        /* ymm2 = [tmp_val, tmp_val, tmp_val, tmp_val] */

    /* Inner loop j vectorized */
    xorq    %rcx, %rcx            /* j = 0 */
.loop_j_vec_2:
    cmpq    %r10, %rcx            /* j < nl_vec? */
    jge     .loop_j_tail_2
    vmovupd (%rax,%rcx,8), %ymm4      /* load D[j:j+3] */
    vmovupd (%rbp,%rcx,8), %ymm3      /* load C[k*nl + j : j+3] */
    vfmadd231pd %ymm2, %ymm3, %ymm4   /* ymm4 += tmp_val * C[j:j+3] */
    vmovupd %ymm4, (%rax,%rcx,8)      /* store D[j:j+3] */
    addq    $4, %rcx
    jmp     .loop_j_vec_2

.loop_j_tail_2:
    cmpq    %rdx, %rcx            /* j < nl? */
    jge     .loop_j_tail_2_done
    vmovsd  (%rax,%rcx,8), %xmm4      /* load D[j] */
    vfmadd231sd %xmm2, (%rbp,%rcx,8), %xmm4  /* xmm4 += tmp_val * C[j] */
    vmovsd  %xmm4, (%rax,%rcx,8)      /* store D[j] */
    addq    $1, %rcx
    jmp     .loop_j_tail_2
.loop_j_tail_2_done:

    /* Next k */
    addq    $1, %r12
    addq    %r14, %rbp            /* C_row_ptr += stride_nl */
    jmp     .loop_k_2

.loop_k_2_done:

    /* Next i */
    addq    $1, %rbx
    addq    %r13, %r15            /* tmp_row_ptr += stride_nj */
    addq    %r14, %rax            /* D_row_ptr += stride_nl */
    jmp     .loop_i_2

.loop_i_2_done:

    /* ============================================================
     * Epilogue
     * ============================================================ */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
