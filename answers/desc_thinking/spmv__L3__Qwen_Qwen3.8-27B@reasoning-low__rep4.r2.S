    .section .text
    .p2align 5
    .globl spmv
    .type spmv, @function

spmv:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # Save arguments into callee-saved registers
    # System V: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x, [rsp+8]=y
    mov    %rdi, %r12            # r12 = nrows
    mov    %rdx, %r14            # r14 = rowptr
    mov    %rcx, %r15            # r15 = col
    mov    %r8,  %rbx            # rbx = val
    mov    %r9,  %r13            # r13 = x
    mov    48(%rsp), %r11        # r11 = y (7th arg, offset by 5 pushes)

    xor    %ecx, %ecx            # i = 0 (row index)

.row_loop:
    cmp    %r12, %rcx
    jae    .done

    # Load CSR row boundaries
    mov    (%r14,%rcx,8), %rax   # rax = rowptr[i]   (start index)
    mov    8(%r14,%rcx,8), %r10  # r10 = rowptr[i+1] (end index)

    # Initialize accumulator
    xorpd  %xmm0, %xmm0          # xmm0 = 0.0

.inner_loop:
    cmp    %r10, %rax
    jae    .row_done
    mov    (%r15,%rax,8), %rdi   # rdi = col[k]
    movsd  (%r13,%rdi,8), %xmm1  # xmm1 = x[col[k]]
    mulsd  (%rbx,%rax,8), %xmm1  # xmm1 = val[k] * x[col[k]]
    addsd  %xmm1, %xmm0          # acc += product
    inc    %rax
    jmp    .inner_loop

.row_done:
    movsd  %xmm0, (%r11,%rcx,8)  # y[i] = acc
    inc    %rcx
    jmp    .row_loop

.done:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .size spmv, .-spmv
