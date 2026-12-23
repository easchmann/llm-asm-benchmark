    .text
    .globl spmv
    .type spmv, @function

    # void spmv(long nrows, long ncols, const long *rowptr, const long *col, 
    #           const double *val, const double *x, double *y)
    #
    # System V x86-64 calling convention:
    #   %rdi = nrows
    #   %rsi = ncols
    #   %rdx = rowptr
    #   %rcx = col
    #   %r8  = val
    #   %r9  = x
    #   [rsp+8] at entry = y (7th argument)

    .p2align 4
spmv:
    # Save callee-saved registers and set up frame
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # Save the 7th argument (y) which is on the stack at [rsp+0] after the pushes
    # At this point:
    # rsp+0 = r15 (just pushed)
    # rsp+8 = r14
    # rsp+16 = r13
    # rsp+24 = r12
    # rsp+32 = rbx
    # rsp+40 = rbp (saved)
    # rsp+48 = return address
    # rsp+56 = y (the 7th argument, which was at [rsp+8] at entry, now shifted)
    #
    # Let's verify: at entry, [rsp] = return addr, [rsp+8] = y
    # After push %rbp: rsp -= 8, [rsp] = rbp, [rsp+8] = ret, [rsp+16] = y
    # After push %rbx: rsp -= 8, [rsp] = rbx, [rsp+8] = rbp, [rsp+16] = ret, [rsp+24] = y
    # After push %r12: rsp -= 8, [rsp] = r12, [rsp+8] = rbx, [rsp+16] = rbp, [rsp+24] = ret, [rsp+32] = y
    # After push %r13: rsp -= 8, [rsp] = r13, [rsp+8] = r12, [rsp+16] = rbx, [rsp+24] = rbp, [rsp+32] = ret, [rsp+40] = y
    # After push %r14: rsp -= 8, [rsp] = r14, [rsp+8] = r13, [rsp+16] = r12, [rsp+24] = rbx, [rsp+32] = rbp, [rsp+40] = ret, [rsp+48] = y
    # After push %r15: rsp -= 8, [rsp] = r15, [rsp+8] = r14, [rsp+16] = r13, [rsp+24] = r12, [rsp+32] = rbx, [rsp+40] = rbp, [rsp+48] = ret, [rsp+56] = y
    #
    # So y is at [rsp+56] or equivalently [rbp+48] where rbp = old rsp (before pushes)
    # Actually, rbp was set to rsp after the first push, so rbp points to the saved rbp.
    # [rbp+0] = saved rbp
    # [rbp+8] = return address
    # [rbp+16] = y
    # [rbp+24] = r15
    # [rbp+32] = r14
    # [rbp+40] = r13
    # [rbp+48] = r12
    # [rbp+56] = rbx
    #
    # Wait, that doesn't seem right. Let me re-trace:
    # Entry: rsp points to return address. [rsp+8] = y
    # push %rbp: pushes old rbp onto stack. rsp -= 8. [rsp] = old rbp.
    # mov %rsp, %rbp: rbp now points to the slot where old rbp was saved.
    # Now:
    # [rbp+0] = old rbp
    # [rbp+8] = return address
    # [rbp+16] = y
    # [rbp+24] = rbx (after push)
    # etc.
    #
    # So y is at [rbp+16]

    mov    16(%rbp), %r15         # r15 = y
    mov    %rdi, %r12            # r12 = nrows
    mov    %rsi, %r13            # r13 = ncols (not really needed)
    mov    %rdx, %r14            # r14 = rowptr
    mov    %rcx, %rbx            # rbx = col
    mov    %r8, %rdx             # rdx = val
    mov    %r9, %rcx             # rcx = x

    # Outer loop: i from 0 to nrows-1
    xor    %rax, %rax            # rax = i = 0

.Lspmv_outer:
    cmp    %r12, %rax
    jge    .Lspmv_done

    # Compute rowptr[i] and rowptr[i+1]
    # rowptr[i] is at r14 + rax*8
    lea    (%r14, %rax, 8), %r8
    mov    (%r8), %r8            # r8 = rowptr[i] (start index k)
    
    # rowptr[i+1] is at r14 + (rax+1)*8
    lea    1(%rax), %r11
    mov    (%r14, %r11, 8), %r9  # r9 = rowptr[i+1] (end index)

    # Accumulator for this row
    xorpd  %xmm0, %xmm0          # xmm0 = 0.0

    # Inner loop: k from r8 to r9-1
    mov    %r8, %rdi             # rdi = k (current index)

.Lspmv_inner:
    cmp    %r9, %rdi
    jge    .Lspmv_next_row

    # col[k]
    lea    (%rbx, %rdi, 8), %r11 # r11 = &col[k]
    mov    (%r11), %r11          # r11 = col[k] (column index)

    # x[col[k]]
    movsd  (%rcx, %r11, 8), %xmm1 # xmm1 = x[col[k]]

    # val[k]
    lea    (%rdx, %rdi, 8), %r10 # r10 = &val[k]
    movsd  (%r10), %xmm2         # xmm2 = val[k]

    # xmm0 += xmm1 * xmm2
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0

    inc    %rdi
    jmp    .Lspmv_inner

.Lspmv_next_row:
    # Store y[i] = xmm0
    lea    (%r15, %rax, 8), %r11 # r11 = &y[i]
    movsd  %xmm0, (%r11)

    inc    %rax
    jmp    .Lspmv_outer

.Lspmv_done:
    pop    %rbx
    pop    %r12
    pop    %r13
    pop    %r14
    pop    %r15
    pop    %rbp
    ret

    .size spmv, .-spmv
