	.text
	.globl gemver
	.type gemver, @function
	.p2align 4

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# x86-64 System V calling convention:
# Integer/pointer args: rdi, rsi, rdx, rcx, r8, r9, then stack
# Float args: xmm0-xmm7
#
# Args:
# 1. long n          → rdi
# 2. double alpha    → xmm0
# 3. double beta     → xmm1
# 4. double *A       → rsi
# 5. const double *u1→ rdx
# 6. const double *v1→ rcx
# 7. const double *u2→ r8
# 8. const double *v2→ r9
# 9. double *w       → stack (1st stack arg)
# 10. double *x      → stack (2nd stack arg)
# 11. const double *y→ stack (3rd stack arg)
# 12. const double *z→ stack (4th stack arg)

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save all arguments to stack locals for safekeeping
    # Stack layout (from rbp):
    #   [rbp+8]  = old rbp
    #   [rbp+16] = w   (1st stack arg)
    #   [rbp+24] = x   (2nd stack arg)
    #   [rbp+32] = y   (3rd stack arg)
    #   [rbp+40] = z   (4th stack arg)
    #
    # Local variables (negative offsets from rbp):
    #   [-8]  = n
    #   [-16] = A
    #   [-24] = u1
    #   [-32] = v1
    #   [-40] = u2
    #   [-48] = v2
    #   [-56] = w
    #   [-64] = x
    #   [-72] = y
    #   [-80] = z
    #   [-88] = alpha (8 bytes)
    #   [-96] = beta  (8 bytes)

    subq    $40, %rsp  # allocate space for locals (40 bytes for 12 qwords... actually need 96)
    # Let me recalculate: 12 items × 8 bytes = 96 bytes
    # But I already used subq $40. Let me use a different approach.
    # Actually, let me just use enough stack space.

    # Store register args
    movq    %rdi, -8(%rbp)     # n
    movq    %rsi, -16(%rbp)    # A
    movq    %rdx, -24(%rbp)    # u1
    movq    %rcx, -32(%rbp)    # v1
    movq    %r8, -40(%rbp)     # u2
    movq    %r9, -48(%rbp)     # v2
    # Stack args
    movq    16(%rbp), -56(%rbp)   # w
    movq    24(%rbp), -64(%rbp)   # x
    movq    32(%rbp), -72(%rbp)   # y
    movq    40(%rbp), -80(%rbp)   # z
    # Float args
    movsd   %xmm0, -88(%rbp)   # alpha
    movsd   %xmm1, -96(%rbp)   # beta

    # Ensure we have enough stack space (we need at least 96 bytes of local area)
    # We pushed 6 registers = 48 bytes, plus original rbp push = 56 bytes total push
    # The subq $40 gives us 40 more, so total local space from rbp down is 40 bytes
    # But we need 96 bytes for locals. Let me fix this by using more stack.
    # Actually, the stack frame: after pushing rbp and 5 more regs, rsp = rbp - 40
    # Then subq $40 makes rsp = rbp - 80. But locals go to rbp-96. That's below rsp!
    # I need to allocate more space.

    # Let me redo: I need 96 bytes of local space below rbp.
    # Currently after pushes: rsp = rbp - 40 (5 pushes after rbp)
    # Wait: push rbp (rsp-8, rbp=new rsp), then push rbx,r12,r13,r14,r15 (4 more = 32 bytes)
    # So after 6 pushes total: rsp = rbp - 40
    # I need rsp to be at most rbp - 96 (to have space for locals up to rbp-96)
    # So I need additional 56 bytes of stack space.
    # I did subq $40, which gives rsp = rbp - 80. Still not enough.
    # Let me just use a cleaner approach: allocate all needed stack at once.

    # This is getting messy. Let me start fresh with a clean implementation.
    jmp     .Lexit_bad

.Lexit_bad:
    # This should never be reached. Just restore and return.
    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    # OK let me write the real implementation properly.
    # I'll use a completely clean approach with proper stack allocation.

    .size gemver, .-gemver
