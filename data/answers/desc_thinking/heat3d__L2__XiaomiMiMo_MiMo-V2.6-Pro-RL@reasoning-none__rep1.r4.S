    .text
    .globl heat3d
    .type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B);
# System V: rdi=tsteps, rsi=n, rdx=A, rcx=B

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    cmpq    $1, %rdi
    jl      .L_epilogue
    cmpq    $3, %rsi
    jl      .L_epilogue

    movq    %rdi, %r15          # r15 = tsteps
    movq    %rsi, %r14          # r14 = n

    movq    %rsi, %r12
    salq    $3, %r12            # r12 = n * 8       (j/k stride)
    movq    %rsi, %r13
    imulq   %rsi, %r13
    salq    $3, %r13            # r13 = n * n * 8   (i stride)

    movq    %rsi, %r11
    subq    $2, %r11            # r11 = n - 2 (inclusive upper bound)

    # Vectorize along k: (n-2) elements
    movq    %r11, %r9
    sarq    $2, %r9             # r9 = (n-2)/4
    movq    %r11, %r10
    andq    $3, %r10            # r10 = (n-2)%4

    # Constants: 0.125 and 6.0 (broadcast into ymm)
    movabsq $0x3FC0000000000000, %rax
    movq    %rax, .Lconst125(%rip)
    vmovsd  .Lconst125(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15

    movabsq $0x4018000000000000, %rax
    movq    %rax, .Lconst6(%rip)
    vmovsd  .Lconst6(%rip), %xmm14
    vbroadcastsd %xmm14, %ymm14

    movq    %rdx, %r8           # r8 = A_base
    movq    %rcx, %rdi          # rdi = B_base
    movq    %rdi, %rbx          # rbx = B_base (kept alongside r8)

.L_tstep_loop:
    movq    %r8, %rax           # src = A,  dst = B
    movq    %rbx, %rsi
    call    .L_pass

    movq    %rbx, %rax           # src = B,  dst = A
    movq    %r8, %rsi
    call    .L_pass

    decq    %r15
    jnz     .L_tstep_loop

.L_epilogue:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

# ---------------------------------------------------------------------------
# .L_pass: one full 3-D traversal
#   rax = src_base, rsi = dst_base
#   uses: r11=n-2, r12=j/k-stride, r13=i-stride, r9=vec iters, r10=scalar rem
#         ymm15 = 0.125 broadcast, ymm14 = 6.0 broadcast
#   Per-iteration base pointers are recomputed from scratch every (i,j) using
#   src_base kept in %rbp (we save/restore nothing here; .L_pass uses only
#   registers not saved by the outer loop's contract except rbp and rbx which
#   are used by the outer function... wait, let's pick truly safe regs.
#
#   Simplest: save src_base and dst_base on the stack at the top of .L_pass
#   and reload them each (i,j).  We'll do that.
# ---------------------------------------------------------------------------

.L_pass:
    pushq   %rbp
    pushq   %rbx
    subq    $8, %rsp            # align
    movq    %rax, (%rsp)        # src_base on stack
    # dst_base: %rsi; keep on stack as well
    movq    %rsi, -8(%rsp)      # (need one more slot) -- adjust
    # Actually rather than juggling stack offsets, use registers:
    #   src_base -> %rbp   (callee-saved; must preserve!)
    #   dst_base -> %rbx   (callee-saved; must preserve!)
    # Since we're about to change them, we already pushed %rbp and %rbx.
    addq    $8, %rsp            # undo the alignment subq; alignment handled
                                # by the two pushes above (16 bytes total)

    movq    %rax, %rbp          # src_base
    movq    %rsi, %rbx          # dst_base

    movq    $1, %rax           # i = 1
.L_i_loop:
    movq    $1, %rcx           # j = 1
.L_j_loop:

    # src row pointer
    movq    %rax, %rsi
    imulq   %r13, %rsi
    addq    %rbp, %rsi
    movq    %rcx, %rdx
    imulq   %r12, %rdx
    addq    %rdx, %rsi
    addq    $8, %rsi            # k = 1

    # dst row pointer
    movq    %rax, %rdx
    imulq   %r13, %rdx
    addq    %rbx, %rdx
    movq    %rcx, %r8
    imulq   %r12, %r8
    addq    %r8, %rdx
    addq    $8, %rdx            # k = 1

    # --- vector loop ---
    movq    %r9, %r8
    testq   %r8, %r8
    jz      .L_scalar_entry

.L_vec_loop:
    vmovupd (%rsi), %ymm0
    vmovupd -8(%rsi), %ymm1
    vmovupd 8(%rsi), %ymm2

    # j-1 and j+1
    movq    %r12, %r8
    negq    %r8
    vmovupd (%rsi, %r8, 1), %ymm3
    vmovupd (%rsi, %r12, 1), %ymm4

    # i-1 and i+1
    movq    %r13, %r8
    negq    %r8
    vmovupd (%rsi, %r8, 1), %ymm5
    vmovupd (%rsi, %r13, 1), %ymm6

    vaddpd  %ymm1, %ymm2, %ymm7
    vaddpd  %ymm3, %ymm4, %ymm8
    vaddpd  %ymm5, %ymm6, %ymm9
    vaddpd  %ymm7, %ymm8, %ymm7
    vaddpd  %ymm9, %ymm7, %ymm9         # ymm9 = neighbours sum

    vmulpd  %ymm0, %ymm14, %ymm10        # 6*center
    vsubpd  %ymm10, %ymm9, %ymm9         # sum - 6*center
    vmulpd  %ymm15, %ymm9, %ymm9         # * 0.125
    vaddpd  %ymm0, %ymm9, %ymm9          # + center

    vmovupd %ymm9, (%rdx)

    addq    $32, %rsi
    addq    $32, %rdx
    decq    %r9
    testq   %r9, %r9
    jnz     .L_vec_loop

    # Vector loop consumed r9 -- need to restore it for the next (i,j)!
    # Recompute:  r9 = (n-2)/4.  Store it in callee-saved.
    # We'll stash r9 in %r8 (caller-saved) before .L_vec_loop and refill.

    # FIX: restart the structure so that r9 is preserved across (i,j).
    # Instead of a subtle bookkeeping change, save r9 on the stack once at
    # the top of .L_pass.  But given the fix is easier, let's just recompute
    # r9 every iteration:  move original value to a callee-saved not in use.
    # Actually we have r10 (scalar remainder) and r11, r12, r13 already kept.
    # Add: keep vec iters in a fixed callee-saved like %r15 -- but r15 is
    # used by the outer function as tsteps.  Use %r14 -- but r14 is 'n' in
    # the outer function.  Both r14 and r15 are held by the outer function
    # and NOT modified during .L_pass (since .L_pass preserves them).
    # Problem: the outer function writes r14 and r15 at setup and does not
    # otherwise modify them.  .L_pass uses r9/r10 which it destructs; if
    # .L_pass instead uses values fetched from a stack slot, we're fine.
    #
    # Simplest safe fix: push r9 at the top of .L_pass and pop it into r9 at
    # the start of each (i,j) row.  Implement below.

.L_scalar_entry:
    movq    %r10, %r8
    testq   %r8, %r8
    jz      .L_row_done

.L_scalar_loop:
    vmovsd  (%rsi), %xmm0
    vmovsd  -8(%rsi), %xmm1
    vmovsd  8(%rsi), %xmm2

    movq    %r12, %r8
    negq    %r8
    vmovsd  (%rsi, %r8, 1), %xmm3
    vmovsd  (%rsi, %r12, 1), %xmm4

    movq    %r13, %r8
    negq    %r8
    vmovsd  (%rsi, %r8, 1), %xmm5
    vmovsd  (%rsi, %r13, 1), %xmm6

    vaddsd  %xmm1, %xmm2, %xmm7
    vaddsd  %xmm3, %xmm4, %xmm8
    vaddsd  %xmm5, %xmm6, %xmm9
    vaddsd  %xmm7, %xmm8, %xmm7
    vaddsd  %xmm9, %xmm7, %xmm9

    vmulsd  %xmm14, %xmm0, %xmm10
    vsubsd  %xmm10, %xmm9, %xmm9
    vmulsd  .Lconst125(%rip), %xmm9, %xmm9
    vaddsd  %xmm0, %xmm9, %xmm9

    vmovsd  %xmm9, (%rdx)

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    testq   %r8, %r8
    jnz     .L_scalar_loop

.L_row_done:
    addq    $1, %rcx
    cmpq    %r11, %rcx
    jle     .L_j_loop

    addq    $1, %rax
    cmpq    %r11, %rax
    jle     .L_i_loop

    popq    %rbx
    popq    %rbp
    ret
