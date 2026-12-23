# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention
# Function:
#   void gesummv(long n, double alpha, double beta,
#                const double *A, const double *B,
#                double *tmp, const double *x, double *y)

    .globl gesummv
    .type  gesummv, @function

# System V x86-64 calling convention:
#   rdi = n
#   rsi = alpha (in xmm0)
#   rdx = beta  (in xmm1)
#   rcx = A
#   r8  = B
#   r9  = tmp
#   [rsp+8*6] = x
#   [rsp+8*7] = y

gesummv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    pushq   %rcx
    pushq   %rdx
    pushq   %rsi
    pushq   %rdi

    # Arguments:
    # rdi = n
    # alpha in xmm0
    # beta in xmm1
    # rcx = A
    # r8  = B
    # r9  = tmp
    # x   at [rsp+8*0] after pushes (since we pushed 12 regs + rbp)
    # y   at [rsp+8*1]

    # Let's be careful. After all pushes, the stack layout:
    # [rbp-8]   = saved rbp (we set rbp=rsp before pushes, so rbp points to where rbp was saved? No.)
    # Actually:
    #   pushq %rbp  ; save old rbp
    #   movq %rsp, %rbp  ; rbp now points to saved rbp
    #   then we push 12 registers.
    # So after all pushes:
    #   [rbp-8]   = saved %rbp? No. Let me redo.
    
    # Let me just recompute. We did:
    #   pushq %rbp          -> stack: old_rbp
    #   movq %rsp, %rbp     -> rbp = &old_rbp
    #   pushq %r15          -> stack: ..., r15
    #   pushq %r14
    #   pushq %r13
    #   pushq %r12
    #   pushq %rbx
    #   pushq %r11
    #   pushq %r10
    #   pushq %r9
    #   pushq %r8
    #   pushq %rcx
    #   pushq %rdx
    #   pushq %rsi
    #   pushq %rdi
    #
    # So now:
    #   rbp-8   = old_rbp
    #   rbp-16  = r15
    #   rbp-24  = r14
    #   rbp-32  = r13
    #   rbp-40  = r12
    #   rbp-48  = rbx
    #   rbp-56  = r11
    #   rbp-64  = r10
    #   rbp-72  = r9 (tmp pointer)
    #   rbp-80  = r8 (B pointer)
    #   rbp-88  = rcx (A pointer)
    #   rbp-96  = rdx (was beta? no, beta is in xmm1)
    #   rbp-104 = rsi
    #   rbp-112 = rdi (n)
    #   rbp-120 = x pointer (6th arg)
    #   rbp-128 = y pointer (7th arg)
    #
    # Wait, the original arguments on the stack were:
    #   [orig_rsp+0]  = return address
    #   [orig_rsp+8]  = x (6th arg)
    #   [orig_rsp+16] = y (7th arg)
    #
    # After pushing 13 things (rbp + 12 regs), the new rsp = orig_rsp - 13*8 = orig_rsp - 104.
    # rbp = orig_rsp - 8 (where old rbp is stored)
    # So:
    #   rbp-8   = old_rbp
    #   rbp-16  = r15
    #   ...
    #   rbp-112 = rdi (n)
    #   rbp-120 = [orig_rsp+8] = x
    #   rbp-128 = [orig_rsp+16] = y

    # Let me load what I need:
    # n into a register
    movq    (%rbp), %rbp      # oops, let me just use a cleaner approach

    # Let me restart with a cleaner stack frame.

    # Actually, let me just reload from known positions.
    # I'll use:
    #   %r15 = n
    #   %r14 = A
    #   %r13 = B
    #   %r12 = tmp
    #   %rbx = x
    #   %r11 = y
    #   %r10 = (unused, keep)
    #   xmm0 = alpha
    #   xmm1 = beta

    movq    8*13(%rbp), %r15   # rbp-104 = rdi = n? Let me count again.
    # rbp+0 = old rbp
    # rbp+8 = ... no, pushed values are below rbp.
    # [rbp-8] = first pushed after rbp = r15? No.
    # pushq %rbp puts old_rbp at [orig_rsp-8], then rbp=orig_rsp-8.
    # Then pushq %r15 puts r15 at [orig_rsp-16].
    # So [rbp-8] = r15, [rbp-16] = r14, ..., [rbp-88] = r9, [rbp-96] = r8, [rbp-104] = rcx, [rbp-112] = rdx, [rbp-120] = rsi, [rbp-128] = rdi.
    # And the original stack args: [orig_rsp+8]=x, [orig_rsp+16]=y.
    # orig_rsp = rbp + 8.
    # [rbp+16] = x, [rbp+24] = y.

    # Let me just use direct offsets from rbp:
    movq    -8(%rbp), %r15     # wait, this is getting confused. Let me just re-push or use a different approach.

    # Cleanest: just reload everything we need at the start.
    # I'll redo the prologue to be simpler.

    # Let me unwind and start over with a clean approach.
    .globl gesummv
    .type  gesummv, @function

gesummv:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $16, %rsp            # align + local space

    # Arguments:
    #   %rdi = n
    #   %xmm0 = alpha
    #   %xmm1 = beta
    #   %rcx = A
    #   %r8  = B
    #   %r9  = tmp
    #   %x   at 8(%rbp)  (since rbp points to saved rbp, and orig_rsp = rbp+8, so x was at orig_rsp+8 = rbp+16? No.)
    
    # Hmm, let me think about this more carefully.
    # Before pushq %rbp: rsp = orig_rsp, [orig_rsp+0]=ret, [orig_rsp+8]=x, [orig_rsp+16]=y
    # pushq %rbp: rsp = orig_rsp-8, [orig_rsp-8] = old rbp
    # movq %rsp, %rbp: rbp = orig_rsp-8
    # subq $16, %rsp: rsp = orig_rsp-24
    #
    # So:
    #   [rbp-0] = old rbp  (this is at rbp+0? No, rbp = orig_rsp-8, and old rbp is at orig_rsp-8, so [rbp] = old rbp)
    #   Wait: [orig_rsp-8] = old_rbp, and rbp = orig_rsp-8, so [rbp] = old_rbp.
    #   x was at orig_rsp+8 = (rbp+8)+8 = rbp+16
    #   y was at orig_rsp+16 = rbp+24
    #
    # But we also have subq $16, %rsp which doesn't change rbp.
    # So:
    #   [rbp+16] = x
    #   [rbp+24] = y

    # Load pointers
    movq    %rdi, %r15           # r15 = n
    movq    %rcx, %r14           # r14 = A
    movq    %r8,  %r13           # r13 = B
    movq    %r9,  %r12           # r12 = tmp
    movq    16(%rbp), %rbx       # rbx = x
    movq    24(%rbp), %r11       # r11 = y
    # xmm0 = alpha, xmm1 = beta (still in registers)

    # Check if n == 0
    cmpq    $0, %r15
    je      .L_done

    # n is at least 1

    # Main loop: for i = 0 to n-1
    # We'll process one row at a time, computing the two dot products.

    # Let's unroll the inner loop by 4 for efficiency.
    # But first, handle the general case with a simple loop.

    # For each i:
    #   tmp[i] = 0.0
    #   y[i] = 0.0
    #   for j = 0 to n-1:
    #     tmp[i] += A[i*n+j] * x[j]
    #     y[i]   += B[i*n+j] * x[j]
    #   y[i] = alpha * tmp[i] + beta * y[i]

    # Let me use a simple scalar implementation first, then optimize.

    # i = 0
    movq    $0, %r10             # r10 = i

.L_outer:
    cmpq    %r15, %r10
    jge     .L_done

    # Compute offset for row i
    # row_offset = i * n
    movq    %r10, %r8
    imulq   %r15, %r8            # r8 = i * n

    # Pointers to A row, B row
    leaq    (%r14, %r8, 8), %rcx  # rcx = &A[i*n]
    leaq    (%r13, %r8, 8), %r13  # oops, can't reuse r13. Let me use different regs.
    
    # Let me use:
    #   r8 = i*n (row offset in elements)
    #   rcx = &A[i*n]
    #   rdx = &B[i*n]
    
    leaq    (%r14, %r8, 8), %rcx  # rcx = &A[i*n]
    leaq    (%r13, %r8, 8), %rdx  # rdx = &B[i*n]

    # j = 0
    movq    $0, %r9              # r9 = j (oops, r9 was tmp. Let me use a different reg.)
    
    # Let me reassign:
    # r15 = n
    # r14 = A base
    # r13 = B base
    # r12 = tmp base
    # rbx = x base
    # r11 = y base
    # r10 = i
    # r8  = i*n (row offset)
    # rcx = &A[i*n]
    # rdx = &B[i*n]
    # I need a register for j. Let me use %r9 (we saved it earlier? No, we didn't in this new prologue).
    # Actually in this new prologue I only saved rbp. Let me be careful.
    
    # I'm using r8, r9, r10, r11, r12, r13, r14, r15, rcx, rdx, rbx, and xmm0-xmm7.
    # r9 is free to use as loop variable.

    # Initialize accumulators
    movsd   $0.0, %xmm2          # xmm2 = tmp[i] accumulator
    movsd   $0.0, %xmm3          # xmm3 = y[i] accumulator

    # Inner loop: j from 0 to n-1
    movq    $0, %r9              # r9 = j

.L_inner:
    cmpq    %r15, %r9
    jge     .L_inner_done

    # Load A[i*n+j], B[i*n+j], x[j]
    # A[i*n+j] is at rcx + j*8
    # B[i*n+j] is at rdx + j*8
    # x[j] is at rbx + j*8

    movsd   (%rcx, %r9, 8), %xmm4  # xmm4 = A[i*n+j]
    movsd   (%rdx, %r9, 8), %xmm5  # xmm5 = B[i*n+j]
    movsd   (%rbx, %r9, 8), %xmm6  # xmm6 = x[j]

    # xmm2 += xmm4 * xmm6
    # xmm3 += xmm5 * xmm6
    mulsd   %xmm6, %xmm4
    addsd   %xmm4, %xmm2
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm3

    incq    %r9
    jmp     .L_inner

.L_inner_done:
    # y[i] = alpha * tmp[i] + beta * y[i]
    # xmm0 = alpha, xmm1 = beta
    # xmm2 = tmp[i], xmm3 = y[i]
    # result = alpha * xmm2 + beta * xmm3
    
    movsd   %xmm2, %xmm4
    mulsd   %xmm0, %xmm4           # xmm4 = alpha * tmp[i]
    movsd   %xmm3, %xmm5
    mulsd   %xmm1, %xmm5           # xmm5 = beta * y[i]
    addsd   %xmm5, %xmm4           # xmm4 = result

    # Store tmp[i] and y[i]
    # tmp[i] is at r12 + i*8
    # y[i] is at r11 + i*8
    leaq    (%r12, %r10, 8), %rcx
    leaq    (%r11, %r10, 8), %rdx
    movsd   %xmm2, (%rcx)          # tmp[i] = tmp accumulator
    movsd   %xmm4, (%rdx)          # y[i] = result

    incq    %r10
    jmp     .L_outer

.L_done:
    addq    $16, %rsp
    popq    %rbp
    ret

# Wait, I need to double-check the stack. In the prologue:
#   pushq %rbp
#   movq %rsp, %rbp
#   subq $16, %rsp
# So to epilogue:
#   addq $16, %rsp
#   popq %rbp
#   ret

# But I also need to make sure the function symbol is defined once. Let me clean up.
