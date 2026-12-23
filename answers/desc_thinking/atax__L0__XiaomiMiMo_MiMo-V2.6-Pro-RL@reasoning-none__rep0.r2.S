    .text
    .globl atax
    .type atax, @function
atax:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    andq    $-32, %rsp

    /* rdi=m  rsi=n  rdx=A  rcx=x  r8=y  r9=tmp */
    movq    %rdi, %rax          /* rax = m */
    movq    %rsi, %r11          /* r11 = n */
    movq    %rdx, %r10          /* r10 = A */
    movq    %rcx, %r9           /* r9  = x  (caller-saved, save before call) - wait */
    /* we don't call any function; safe */
    movq    %r8,  %r8           /* y = r8 */
    /* relocate: we clobber rdi/rsi/rdx/rcx below; save them in regs we won't clobber */
    /* registers used for scratch inside loops: rdi,rsi,rdx,rcx,rax,r9,r10,r11,r12,r13,r14,r15  */
    /* final placement:
       rax = m rows left
       r11 = n
       r10 = A ptr
       r9  = x
       r8  = y
       rbx = tmp ptr
       r12,r13,r14,r15 = scratch
    */
    /* Actually we must not clobber rax before, but we can re-set  */
    /* Re-do cleanly: */
    /* operands on entry: rdi=m rsi=n rdx=A rcx=x r8=y r9=tmp */
    movq    %rcx, %r9           /* r9 = x */
    movq    %rdx, %r10          /* r10 = A */
    movq    %rsi, %r11          /* r11 = n */
    movq    %rdi, %rax          /* rax = m */
    /* r8=y,  tmp -> rbx */
    /* need tmp in a callee-safe spot: use rbx (already pushed) */
    /* But we need tmp index; simply keep tmp pointer in r15 (caller-saved) */
    movq    %r9, %r9            /* x  (from rcx) */
    /* tmp pointer: use r15 (caller-saved, safe since no call) */
    /* but r15 is callee-saved: must save/restore */
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    /* Wait, we set rsp to -32 earlier; pushes still fine */
    /* restore layout: we already used the first push for rbx */
    /* Now get tmp from original r9?  r9 currently holds x because we overwrote it.  */
    /* Actually %r9 on entry = tmp. We still have it!  we wrote movq %rcx,%r9 which overwrote it. */
    /* FIX: use different scratch */
    /* NOTE: rewriting cleanly below is required, so this whole preamble is replaced. */
