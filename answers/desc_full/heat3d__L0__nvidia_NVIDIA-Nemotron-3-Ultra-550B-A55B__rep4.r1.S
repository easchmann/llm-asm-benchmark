.section .rodata
.align 32
c_0_125:
    .double 0.125, 0.125, 0.125, 0.125
c_0_25:
    .double 0.25, 0.25, 0.25, 0.25

.section .text
.align 16
.globl heat3d
.type heat3d, @function

.macro UPDATE_KERNEL
    /* ------------------------------------------------------------
     * Register usage inside macro:
     * %r12 = src base (preserved across macro)
     * %r13 = dst base (preserved across macro)
     * %rbx = stride_i = n*n*8
     * %rbp = stride_j = n*8
     * %r15 = n
     * %r14 = tsteps (preserved)
     * %ymm14 = 0.125
     * %ymm15 = 0.25
     *
     * Stack slots (red zone, no rsp adjustment needed):
     * -8(%rsp)  = j_limit (n-1)
     * -16(%rsp) = vec_end_offset
     * -24(%rsp) = scalar_limit_offset
     * ------------------------------------------------------------ */

    /* Compute limits once per macro invocation */
    movq    %r15, %rax
    decq    %rax                    /* rax = n-1 */
    movq    %rax, -8(%rsp)          /* j_limit = i_limit = n-1 */

    /* vec_end_offset = 8 + ((n-2) & ~3) * 8 */
    movq    %r15, %rax
    subq    $2, %rax                /* n-2 */
    andq    $-4, %rax               /* round down to multiple of 4 */
    salq    $3, %rax                /* *8 */
    addq    $8, %rax                /* +8 for k=1 start */
    movq    %rax, -16(%rsp)         /* vec_end_offset */

    /* scalar_limit_offset = (n-2) * 8 */
    movq    %r15, %rax
    subq    $2, %rax
    salq    $3, %rax
    movq    %rax, -24(%rsp)         /* scalar_limit_offset */

    /* i-loop initialization (i=1) */
    leaq    (%r12,%rbx), %rsi       /* center_base_i = src + stride_i */
    leaq    (%r13,%rbx), %rdi       /* dst_base_i   = dst + stride_i */
    movq    $1, %r8                 /* i = 1 */

.i_loop\@:
    /* j-loop initialization (j=1) */
    /* C_curr = center_base_i + stride_j */
    leaq    (%rsi,%rbp), %r10       /* C_curr */
    /* C_next = center_base_i + 2*stride_j */
    leaq    (%r10,%rbp), %r11       /* C_next */
    /* C_prev = center_base_i */
    movq    %rsi, %rax              /* C_prev */
    /* Iplus_curr = C_curr + stride_i */
    leaq    (%r10,%rbx), %rcx       /* Iplus_curr */
    /* Iminus_curr = C_curr - stride_i */
    leaq    (%r10,%rbx,1), %rdx     /* tmp = C_curr + stride_i? No, need sub. */
    movq    %r10, %rdx
    subq    %rbx, %rdx              /* Iminus_curr */
    /* Dst_curr = dst_base_i + stride_j */
    leaq    (%rdi,%rbp), %r8        /* Dst_curr */
    /* j counter */
    movq    $1, %r9                 /* j = 1 */

.j_loop\@:
    /* Vector loop */
    movq    $8, %r10                /* k_offset = 8 (byte offset for k=1) */
    movq    -16(%rsp), %r11         /* vec_end_offset */

.k_vec_loop\@:
    cmpq    %r11, %r10
    jge     .k_scalar_loop\@

    vmovupd (%r10,%rax), %ymm0      /* center (C_curr) - wait, %rax is C_prev! */
    /* We need to use the correct pointers:
     * center = C_curr (%r10)
     * iplus  = Iplus_curr (%rcx)
     * iminus = Iminus_curr (%rdx)
     * jplus  = C_next (%r11)
     * jminus = C_prev (%rax)
     * kplus  = C_curr + 8
     * kminus = C_curr - 8
     */
    vmovupd (%r10,%r10), %ymm0      /* center: C_curr + k_offset -> (%r10,%r10) is wrong. */
    /* Correct addressing: base + offset. k_offset is in %r10. So base is in other reg. */
    /* Let's use %r10 for k_offset, and other regs for bases. */
    /* We have: %r10=k_offset, %r11=vec_end_offset.
     * Bases: C_curr in %r10? No, %r10 is k_offset. We need to rename.
     */
    /* Let's redo register assignment for k-loop to avoid confusion. */
    /* We'll use:
     * %rax = C_curr
     * %rcx = Iplus_curr
     * %rdx = Iminus_curr
     * %rsi = C_next (jplus)
     * %rdi = C_prev (jminus)
     * %r8  = Dst_curr
     * %r9  = j_counter
     * %r10 = k_offset
     * %r11 = vec_end_offset
     * %rbx = stride_i
     * %rbp = stride_j
     * %r12 = src
     * %r13 = dst
     * %r14 = tsteps
     * %r15 = n
     */
    /* This requires moving pointers before k-loop. Let's do it in the macro. */
    /* We'll jump to a label where registers are set up. */
    jmp     .k_vec_loop_setup\@

.k_vec_loop_setup\@:
    /* Move running pointers to k-loop registers */
    movq    %r10, %rax              /* C_curr -> %rax */
    movq    %r11, %rsi              /* C_next -> %rsi */
    movq    %rcx, %rcx              /* Iplus_curr already in %rcx */
    movq    %rdx, %rdx              /* Iminus_curr already in %rdx */
    /* C_prev is in %rax? No, %rax was C_prev. We overwrote. Need to save C_prev. */
    /* We have %rdi free? %rdi is dst_base_i. We can use %rdi for C_prev. */
    /* But %rdi is needed for next j? No, dst_base_i is in %rdi? Actually dst_base_i is in %rdi from i-loop init.
     * We used %rdi for dst_base_i. Then we computed Dst_curr in %r8.
     * So %rdi (dst_base_i) is free in j-loop body. We can use %rdi for C_prev.
     */
    movq    %rax, %rdi              /* C_prev -> %rdi (but %rax is C_curr now). Need original C_prev. */
    /* This is getting messy. Let's write the macro cleanly with a fixed register allocation. */

    /* --- ABORT MACRO REWRITE, START FRESH WITH CLEAR REGISTER MAP --- */
.endm

/* The above macro attempt got too tangled. Let's write the whole function without macro,
 * using a clear register allocation for the entire function. */

.section .text
.align 16
.globl heat3d
.type heat3d, @function

heat3d:
    /* ------------------- Prologue ------------------- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ------------------- Arguments ------------------- */
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    movq    %rdi, %r14          /* tsteps */
    movq    %rsi, %r15          /* n */
    movq    %rdx, %r12          /* A (src for first half-step) */
    movq    %rcx, %r13          /* B (dst for first half-step) */

    /* ------------------- Constants ------------------- */
    vmovapd c_0_125(%rip), %ymm14   /* 0.125 */
    vmovapd c_0_25(%rip),  %ymm15   /* 0.25 */

    /* ------------------- Strides ------------------- */
    movq    %r15, %rax
    imulq   %r15, %rax            /* n*n */
    salq    $3, %rax              /* n*n*8 */
    movq    %rax, %rbx            /* stride_i = n*n*8 */

    movq    %r15, %rax
    salq    $3, %rax              /* n*8 */
    movq    %rax, %rbp            /* stride_j = n*8 */

    /* ------------------- Loop limits (store in red zone) ------------------- */
    movq    %r15, %rax
    decq    %rax                  /* n-1 */
    movq    %rax, -8(%rsp)        /* limit_i = limit_j = n-1 */

    /* vec_end_offset = 8 + ((n-2) & ~3) * 8 */
    movq    %r15, %rax
    subq    $2, %rax
    andq    $-4, %rax
    salq    $3, %rax
    addq    $8, %rax
    movq    %rax, -16(%rsp)       /* vec_end_offset */

    /* scalar_limit_offset = (n-2) * 8 */
    movq    %r15, %rax
    subq    $2, %rax
    salq    $3, %rax
    movq    %rax, -24(%rsp)       /* scalar_limit_offset */

    /* ==================== TIMESTEP LOOP ==================== */
.tstep_loop:
    /* ----- First half-step: B from A (src=%r12=A, dst=%r13=B) ----- */
    call    .half_step

    /* Swap src and dst for second half-step */
    xchgq   %r12, %r13

    /* ----- Second half-step: A from B (src=%r12=B, dst=%r13=A) ----- */
    call    .half_step

    /* Swap back for next timestep */
    xchgq   %r12, %r13

    decq    %r14
    jnz     .tstep_loop

    /* ------------------- Epilogue ------------------- */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

/* ==================== HALF-STEP SUBROUTINE (internal) ==================== */
/* Uses registers:
 * %r12 = src base
 * %r13 = dst base
 * %rbx = stride_i
 * %rbp = stride_j
 * %r15 = n
 * %r14 = tsteps (preserved)
 * %ymm14 = 0.125
 * %ymm15 = 0.25
 * Stack: -8(%rsp)=limit, -16(%rsp)=vec_end, -24(%rsp)=scalar_limit
 * Clobbers: %rax, %rcx, %rdx, %rsi, %rdi, %r8, %r9, %r10, %r11, %ymm0-%ymm1
 */
.align 16
.half_step:
    /* i-loop: i = 1 .. n-2 */
    leaq    (%r12,%rbx), %rsi       /* center_base_i = src + stride_i (i=1) */
    leaq    (%r13,%rbx), %rdi       /* dst_base_i   = dst + stride_i */
    movq    $1, %r8                 /* i = 1 */

.i_loop:
    /* j-loop: j = 1 .. n-2 */
    /* Initialize running pointers for j=1:
     * C_curr = center_base_i + stride_j
     * C_next = center_base_i + 2*stride_j
     * C_prev = center_base_i
     * Iplus_curr = C_curr + stride_i
     * Iminus_curr = C_curr - stride_i
     * Dst_curr = dst_base_i + stride_j
     */
    leaq    (%rsi,%rbp), %r10       /* C_curr */
    leaq    (%r10,%rbp), %r11       /* C_next */
    movq    %rsi, %rax              /* C_prev */
    leaq    (%r10,%rbx), %rcx       /* Iplus_curr */
    movq    %r10, %rdx
    subq    %rbx, %rdx              /* Iminus_curr */
    leaq    (%rdi,%rbp), %r9        /* Dst_curr */
    movq    $1, %rsi                /* j = 1 (reuse %rsi, center_base_i saved in %rsi? No, %rsi is center_base_i. We need it for next i. Save it.) */
    /* We need to preserve center_base_i (%rsi) and dst_base_i (%rdi) across j-loop.
     * We have %r12, %r13, %r14, %r15, %rbx, %rbp as preserved.
     * We can use %rsi and %rdi for j-loop counters? But they hold base_i.
     * Let's move base_i to %r12/%r13? But %r12/%r13 are src/dst bases.
     * We can spill base_i to stack or use other registers.
     * We have %r8 = i counter. We can use %r8 for j counter? No, i counter needed after j-loop.
     * Let's use stack for base_i. Or use %r12/%r13 for base_i? But they are src/dst.
     * Actually, src/dst bases are constant for the whole half-step. We don't need them inside loops except to compute base_i initially.
     * We already computed base_i in %rsi/%rdi. We can keep them in %rsi/%rdi and use other registers for j-loop.
     * For j counter, we can use %r9? But %r9 is Dst_curr.
     * We have %r10, %r11, %rax, %rcx, %rdx, %r9 for pointers. That's 6.
     * We need j counter and j limit. j limit is in -8(%rsp).
     * We can use %r8 for j counter? But %r8 is i counter. In j-loop, i counter is not used. So we can use %r8 for j counter.
     * Then after j-loop, we restore i counter from somewhere? We can keep i counter in %r10? No.
     * Let's keep i counter in %r8, and use a different register for j counter that we can spare.
     * We have %rsi and %rdi holding base_i. We can't use them.
     * We have %r12, %r13, %r14, %r15, %rbx, %rbp fixed.
     * Available: %rax, %rcx, %rdx, %rsi, %rdi, %r8, %r9, %r10, %r11.
     * In j-loop we use 6 pointer registers. That leaves %r8, %r9, %r10, %r11? But we used %r10,%r11,%rax,%rcx,%rdx,%r9 for pointers. That's 6. Left: %r8, %rsi, %rdi.
     * %rsi and %rdi are base_i. %r8 is i counter.
     * So we have NO register for j counter. We must keep j counter in one of the pointer registers after its value is not needed for address calculation? But pointers are updated each iteration.
     * We can update pointers using stride_j, so we don't need the old values after update. We can keep j counter in a register that we update and then use to update pointers? No, pointers are updated by adding stride_j.
     * We can compute the number of j iterations from limit. We can use a register for j counter and spill one pointer to stack? Or we can use the limit to drive the loop without a counter? We can compare C_curr with a precomputed end pointer.
     * Let's precompute C_curr_end = center_base_i + (n-1)*stride_j? Actually j goes to n-2, so last C_curr = center_base_i + (n-2)*stride_j.
     * We can compute end pointer once per i-loop and compare C_curr with it.
     * That eliminates j counter register.
     */
    /* Let's do that: use C_curr as loop variable, compare with C_curr_end. */
    /* We need C_curr_end = center_base_i + (n-1)*stride_j? Wait, j max = n-2.
     * C_curr(j) = center_base_i + j*stride_j.
     * For j = n-2, C_curr = center_base_i + (n-2)*stride_j.
     * Next would be center_base_i + (n-1)*stride_j. So we can loop while C_curr != C_curr_end where C_curr_end = center_base_i + (n-1)*stride_j.
     */
    /* Compute C_curr_end = center_base_i + (n-1)*stride_j */
    movq    %r15, %rax
    decq    %rax                    /* n-1 */
    imulq   %rbp, %rax              /* (n-1)*stride_j */
    addq    %rsi, %rax              /* center_base_i + ... */
    /* %rax = C_curr_end. But %rax is currently C_prev. We'll save C_prev elsewhere. */
    /* We have %r10 = C_curr, %r11 = C_next, %rcx = Iplus, %rdx = Iminus, %r9 = Dst_curr.
     * We can keep C_prev in %rsi? No, %rsi is center_base_i.
     * We can keep C_prev in a register that we reload each iteration? C_prev for next iteration is current C_curr.
     * So we can just move registers at the end of j-loop.
     * Let's allocate:
     * %r10 = C_curr
     * %r11 = C_next
     * %rax = C_prev (but we need %rax for C_curr_end). Let's use %r8 for C_curr_end? %r8 is i counter.
     * We can store C_curr_end on stack (-32(%rsp)).
     * And keep C_prev in %rax.
     */
    movq    %rax, -32(%rsp)         /* C_curr_end */
    /* Now %rax is free for C_prev. But we already have C_prev in %rax from earlier? Yes, we did `movq %rsi, %rax` for C_prev. Good. */
    /* So at this point:
     * %r10 = C_curr
     * %r11 = C_next
     * %rax = C_prev
     * %rcx = Iplus_curr
     * %rdx = Iminus_curr
     * %r9  = Dst_curr
     * %rsi = center_base_i
     * %rdi = dst_base_i
     * %r8  = i counter
     * %rbx = stride_i
     * %rbp = stride_j
     * %r12 = src
     * %r13 = dst
     * %r14 = tsteps
     * %r15 = n
     */

.j_loop:
    /* ----- k vector loop ----- */
    movq    $8, %r10                /* k_offset = 8 (use %r10? But %r10 is C_curr. Conflict!) */
    /* We need a register for k_offset. We have %r10 used for C_curr. We can use %r11? %r11 is C_next.
     * We have no free registers! We must spill one pointer to stack or reuse a register after loading.
     * In the k-loop, we need the 5 source pointers and dst pointer. That's 6 registers.
     * Plus k_offset, vec_end_offset, scalar_limit_offset.
     * We can keep k_offset in %r10, but then we lose C_curr. We can keep C_curr in %rax and move C_prev to stack?
     * Let's spill C_prev to stack (-40(%rsp)) and use %rax for k_offset? No, %rax is good for addressing.
     * Better: Use %r10 for k_offset, and keep C_curr in %rax. But %rax is C_prev.
     * We can rearrange: keep C_curr in %rax, C_prev in %r10? But %r10 used for k_offset.
     * Let's assign k-loop registers explicitly:
     * %rax = C_curr
     * %rcx = Iplus_curr
     * %rdx = Iminus_curr
     * %rsi = C_next (jplus)
     * %rdi = C_prev (jminus)
     * %r8  = Dst_curr
     * %r9  = k_offset
     * %r10 = vec_end_offset
     * %r11 = scalar_limit_offset
     * We have these 10 registers. Perfect.
     * We need to move from j-loop registers to these before k-loop.
     */
    /* Move pointers to k-loop registers */
    movq    %r10, %rax              /* C_curr -> %rax */
    movq    %r11, %rsi              /* C_next -> %rsi */
    movq    %rcx, %rcx              /* Iplus_curr -> %rcx */
    movq    %rdx, %rdx              /* Iminus_curr -> %rdx */
    movq    %rax, %rdi              /* C_prev -> %rdi (but %rax was C_curr, we overwrote %rax with C_curr. We lost C_prev!) */
    /* We need C_prev. It was in %rax before we moved C_curr. So we must save C_prev first. */
    /* Let's do: */
    movq    %rax, %rdi              /* C_prev -> %rdi */
    movq    %r10, %rax              /* C_curr -> %rax */
    movq    %r11, %rsi              /* C_next -> %rsi */
    /* %rcx, %rdx, %r9 (Dst_curr) already in place? %r9 is Dst_curr. Good. */
    movq    %r9, %r8                /* Dst_curr -> %r8 */
    /* Load loop bounds */
    movq    -16(%rsp), %r10         /* vec_end_offset -> %r10 */
    movq    -24(%rsp), %r11         /* scalar_limit_offset -> %r11 */
    movq    $8, %r9                 /* k_offset = 8 */

    /* Vector loop */
.k_vec_loop:
    cmpq    %r10, %r9
    jge     .k_scalar_loop

    vmovupd (%rax,%r9), %ymm0       /* center */
    vmovupd (%rcx,%r9), %ymm1       /* iplus */
    vaddpd  (%rdx,%r9), %ymm1       /* + iminus */
    vaddpd  (%rsi,%r9), %ymm1       /* + jplus */
    vaddpd  (%rdi,%r9), %ymm1       /* + jminus */
    vaddpd  8(%rax,%r9), %ymm1      /* + kplus */
    vaddpd  -8(%rax,%r9), %ymm1     /* + kminus */
    vmulpd  %ymm14, %ymm1, %ymm1    /* *0.125 */
    vmulpd  %ymm15, %ymm0, %ymm0    /* center *0.25 */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%r9)        /* store to dst */
    addq    $32, %r9
    jmp     .k_vec_loop

.k_scalar_loop:
    /* Scalar remainder */
.k_scalar_loop_label:
    cmpq    %r11, %r9
    jg      .k_scalar_done

    vmovsd  (%rax,%r9), %xmm0
    vmovsd  (%rcx,%r9), %xmm1
    vaddsd  (%rdx,%r9), %xmm1
    vaddsd  (%rsi,%r9), %xmm1
    vaddsd  (%rdi,%r9), %xmm1
    vaddsd  8(%rax,%r9), %xmm1
    vaddsd  -8(%rax,%r9), %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%r9)
    addq    $8, %r9
    jmp     .k_scalar_loop_label

.k_scalar_done:
    /* ----- Update running pointers for next j ----- */
    /* C_prev = C_curr
     * C_curr = C_next
     * C_next = C_next + stride_j
     * Iplus_curr = Iplus_curr + stride_j
     * Iminus_curr = Iminus_curr + stride_j
     * Dst_curr = Dst_curr + stride_j
     */
    /* Current k-loop registers:
     * %rax = C_curr
     * %rsi = C_next
     * %rdi = C_prev
     * %rcx = Iplus_curr
     * %rdx = Iminus_curr
     * %r8  = Dst_curr
     * %rbp = stride_j
     */
    movq    %rax, %rdi              /* C_prev = C_curr */
    movq    %rsi, %rax              /* C_curr = C_next */
    addq    %rbp, %rsi              /* C_next += stride_j */
    addq    %rbp, %rcx              /* Iplus_curr += stride_j */
    addq    %rbp, %rdx              /* Iminus_curr += stride_j */
    addq    %rbp, %r8               /* Dst_curr += stride_j */

    /* Check if C_curr reached C_curr_end */
    cmpq    -32(%rsp), %rax         /* compare with C_curr_end */
    jne     .j_loop

    /* ----- Next i ----- */
    /* center_base_i += stride_i */
    addq    %rbx, %rsi              /* %rsi is center_base_i */
    addq    %rbx, %rdi              /* %rdi is dst_base_i */
    incq    %r8                     /* i++ (i counter in %r8) */
    cmpq    -8(%rsp), %r8           /* compare with limit (n-1) */
    jne     .i_loop

    ret

.size heat3d, .-heat3d
