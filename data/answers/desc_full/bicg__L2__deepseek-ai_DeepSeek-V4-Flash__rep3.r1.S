.text
.globl bicg
.type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# Arguments:
#   rdi = m
#   rsi = n
#   rdx = A  (n x m row-major)
#   rcx = s  (length m, output)
#   r8  = q  (length n, output)
#   r9  = p  (length m)
#   8(%rsp) = r (length n) -- after entry, first stack slot is return address

bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Save arguments in callee-saved registers
    movq    %rdi, %r12        # m
    movq    %rsi, %r13        # n
    movq    %rdx, %r14        # A
    movq    %rcx, %rbx        # s
    movq    %r8,  %r15        # q
    movq    %r9,  %rbp        # p (we'll reuse rbp after fixing it up)
    movq    16(%rbp), %r11    # r -- but careful: rbp has just been overwritten!
    # Correct: r is at 8(%rsp)+? Let's compute properly.
    # After entry:
    #   (original rsp) -> return address
    #   (original rsp+8) -> r
    # After pushes: rsp decreased by 6*8 = 48, so r is at (original rsp+8) = (new rsp+56)
    # But rbp was set to rsp after push rbp, so rbp = new_rsp. r is at 56(%rbp).
    # Actually the pushes happened after movq %rsp, %rbp, so:
    #   push rbp: rsp = original-8, rbp = original-8 (now rbp points here)
    #   push rbx: rsp = original-16
    #   push r12: rsp = original-24
    #   push r13: rsp = original-32
    #   push r14: rsp = original-40
    #   push r15: rsp = original-48
    #   So r is at original+8 = (original-48)+56 = rsp+56, and rbp = original-8, so r is at 64(%rbp) because rbp = original-8 and r = original+8 = rbp+16? Let's recalc:
    # rbp = original-8. original = rbp+8. r = original+8 = rbp+16. So r is at 16(%rbp)? Wait, that doesn't seem right either.
    # Let's do this cleanly at the start, before overwriting rbp.
    
    # Restart with clean approach:
    # We'll just load r from the stack at the correct offset.
    # At entry, stack: [ret addr] at %rsp, then [r] at 8(%rsp)
    # After push rbp, %rsp -= 8, so r is at 16(%rsp)? No.
    # Let's just compute the offset after all pushes:
    # After all pushes (6 pushes: rbp, rbx, r12, r13, r14, r15), rsp decreased by 48.
    # Original rsp = entry_rsp. After pushes, rsp = entry_rsp - 48.
    # r is at entry_rsp + 8 = (rsp + 48) + 8 = rsp + 56.
    # Since rbp was set to rsp after the push rbp instruction, rbp = entry_rsp - 8.
    # So r is at (rbp + 8) + 8 = rbp + 16? No: rbp = entry_rsp - 8, so entry_rsp = rbp + 8.
    # r is at entry_rsp + 8 = rbp + 8 + 8 = rbp + 16. Yes!
    
    # So:
    movq    %rdi, %r12        # m
    movq    %rsi, %r13        # n
    movq    %rdx, %r14        # A
    movq    %rcx, %rbx        # s
    movq    %r8,  %r15        # q
    # r9 = p
    # r is at 16(%rbp) but rbp has been overwritten now. We must load r before overwriting rbp.
    
    # Actually we already overwrote rbp in the movq %r9, %rbp instruction. Let's fix by loading r first.
    # I'll redo this correctly from the start.

    # ---- Correct implementation starts here ----
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Now r is at 16(%rbp) (as computed above)
    movq    16(%rbp), %r11    # r pointer
    
    # Save p in a callee-saved register (r10 is caller-saved, so save it)
    movq    %r9, %r10         # p
    pushq   %r10              # save p on stack at some offset
    
    # Now move arguments to callee-saved regs
    movq    %rdi, %r12        # m
    movq    %rsi, %r13        # n
    movq    %rdx, %r14        # A
    movq    %rcx, %rbx        # s
    movq    %r8,  %r15        # q
    
    # p is on stack at (%rsp) after the push
    # r is in r11 (caller-saved, we'll save it too)
    pushq   %r11              # save r on stack at (%rsp) now
    
    # Now stack layout: [r] at (%rsp), [p] at 8(%rsp)
    
    # ---- Compute q = A * p ----
    # q[i] = sum_{j=0}^{m-1} A[i*m+j] * p[j]
    xorl    %r8d, %r8d        # i = 0
.L_bicg_q_outer:
    cmpq    %r13, %r8
    jge     .L_bicg_q_done
    
    # Compute row offset: i*m
    movq    %r8, %rax
    imulq   %r12, %rax
    leaq    (%r14,%rax,8), %rsi   # A row pointer
    
    movq    8(%rsp), %r10     # p pointer
    pxor    %xmm0, %xmm0      # accumulator
    movq    %r12, %r9         # j = 0
.L_bicg_q_inner:
    testq   %r9, %r9
    jle     .L_bicg_q_inner_done
    movsd   (%rsi), %xmm1
    mulsd   (%r10), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    addq    $8, %r10
    decq    %r9
    jmp     .L_bicg_q_inner
.L_bicg_q_inner_done:
    movsd   %xmm0, (%r15,%r8,8)
    incq    %r8
    jmp     .L_bicg_q_outer
.L_bicg_q_done:

    # ---- Compute s = A^T * r ----
    # s[j] = sum_{i=0}^{n-1} A[i*m+j] * r[i]
    xorl    %r9d, %r9d        # j = 0
.L_bicg_s_outer:
    cmpq    %r12, %r9
    jge     .L_bicg_s_done
    
    movq    (%rsp), %r11      # r pointer
    pxor    %xmm0, %xmm0
    xorl    %r8d, %r8d        # i = 0
.L_bicg_s_inner:
    cmpq    %r13, %r8
    jge     .L_bicg_s_inner_done
    
    # compute index A[i*m + j]
    movq    %r8, %rax
    imulq   %r12, %rax
    addq    %r9, %rax
    movsd   (%r14,%rax,8), %xmm1
    mulsd   (%r11,%r8,8), %xmm1
    addsd   %xmm1, %xmm0
    
    incq    %r8
    jmp     .L_bicg_s_inner
.L_bicg_s_inner_done:
    movsd   %xmm0, (%rbx,%r9,8)
    incq    %r9
    jmp     .L_bicg_s_outer
.L_bicg_s_done:

    # Restore stack and return
    addq    $16, %rsp         # remove r and p saves
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size bicg, .-bicg
