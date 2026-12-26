.globl spmv
.text

spmv:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load y from stack at 8(%rsp) after pushes (original arg at 8(%rsp) now)
    movq 8(%rsp), %r9      # r9 = y

    movq %rdx, %r12        # r12 = rowptr
    movq %rcx, %r13        # r13 = col
    movq %r8, %r14         # r14 = val
    movq %r9, %r15         # r15 = x  (actually we need x, but we assigned r15 = y earlier; fix)
    
    # Correct: r15 should be x, not y. We'll use r8 as x base.
    movq %r8, %r15         # r15 = x

    movq %r12, %rsi        # rsi = rowptr (advancing pointer)
    xorl %edi, %edi        # i = 0

outer_loop:
    cmpq %rdi, %rdi        # placeholder, but we need nrows, which is in original rdi
    # We lost original rdi (nrows). Save it.
    # Actually we clobbered rdi, so we need to reload nrows. Let's keep a copy.
    # We'll reload nrows from stack or keep in another callee-saved reg.
    # Instead, plan: keep nrows in rbx from start.
    movq %rdi, %rbx        # save nrows in rbx
    # Now rdi = i in the loop, but we need nrows later. We'll use rbx as nrows.
    # Let's reinitialize rdi = 0 after saving.

    # But we already set rdi = 0 above; we'll adjust.

    # Let's redo properly: at entry, rdi = nrows. We'll push it to stack or keep in rbx.
    # We haven't clobbered rbx yet. Let's movq %rdi, %rbx before using rdi as loop index.

    # The code above clobbered rdi already. Rewriting below.

    # Actually, we should restructure the beginning.

    # We'll write a cleaner version now.
    
    # Save nrows in rbx
    movq %rdi, %rbx        # rbx = nrows

    # Load y from stack
    movq 8(%rsp), %r9      # r9 = y

    movq %rsi, %r12        # rsi = rowptr, but rsi is arg2? Wait, we need to be careful.
    # We'll just write fresh code.

    # Full corrected version:

    # At entry: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x
    # stack: 8(%rsp) = y

    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx        # rbx = nrows
    movq %rdx, %r12        # r12 = rowptr
    movq %rcx, %r13        # r13 = col
    movq %r8, %r14         # r14 = val
    movq %r9, %r15         # r15 = x
    movq 8(%rsp), %r9      # r9 = y (after pushes, original y at 8(%rsp))

    movq %r12, %rsi        # rsi = rowptr (moving pointer)
    xorl %edi, %edi        # i = 0

outer_loop:
    cmpq %rbx, %rdi        # i >= nrows?
    jge done_out

    movq (%rsi), %r10      # start = rowptr[i]
    movq 8(%rsi), %r11     # end = rowptr[i+1]

    cmpq %r10, %r11
    je empty_row

    # Initialize inner pointers
    leaq (%r13,%r10,8), %rdx   # rdx = col + start
    leaq (%r14,%r10,8), %rcx   # rcx = val + start
    movq $0, %rax              # counter = end - start (we'll compute)
    subq %r10, %r11            # r11 = end - start
    movq %r11, %rax            # counter

    xorpd %xmm0, %xmm0         # acc = 0.0

inner_loop:
    testq %rax, %rax
    jz store_acc

    movq (%rdx), %rbx          # col_index
    movsd (%rcx), %xmm1        # a = val[j]
    movsd (%r15,%rbx,8), %xmm2 # x[col_index]
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    addq $8, %rdx
    addq $8, %rcx
    decq %rax
    jmp inner_loop

store_acc:
    movsd %xmm0, (%r9,%rdi,8)  # y[i] = acc
    jmp next_row

empty_row:
    movq $0, (%r9,%rdi,8)      # y[i] = 0.0

next_row:
    incq %rdi
    addq $8, %rsi
    jmp outer_loop

done_out:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
