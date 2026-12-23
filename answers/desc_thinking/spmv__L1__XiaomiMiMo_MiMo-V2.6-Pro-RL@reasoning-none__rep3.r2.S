    .text
    .globl spmv
    .type spmv, @function
spmv:
    push %rbp
    mov %rsp, %rbp
    push %rbx                       # callee-saved (rowptr)
    push %r12                       # callee-saved (col)
    push %r13                       # callee-saved (val)
    push %r14                       # callee-saved (x)
    push %r15                       # callee-saved (y)
    andq $-32, %rsp                 # align stack (for potential aligned ops)

    # System V: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x, y=[rbp+16]
    mov 16(%rbp), %r15              # y

    mov %rdx, %rbx                  # rbx = rowptr
    mov %rcx, %r12                  # r12 = col
    mov %r8, %r13                   # r13 = val
    mov %r9, %r14                   # r14 = x

    xor %ecx, %ecx                  # i = 0

    test %rdi, %rdi
    jle .done

.loop_rows:
    mov (%rbx,%rcx,8), %r8           # r8 = rowptr[i] = kstart
    mov 8(%rbx,%rcx,8), %r9           # r9 = rowptr[i+1] = kend

    cmp %r8, %r9
    jle .empty_row

    # quota = len/2
    mov %r9, %rax
    sub %r8, %rax                   # rax = len
    shr $1, %rax                    # rax = len/2
    jz .remainder_scalar_pre

    # acc = 0.0
    xorpd %xmm8, %xmm8

    # prepare scale mask = 0.0, ~0.0 (for blendv)
    xorpd %xmm0, %xmm0
    pcmpeqq %xmm1, %xmm1           # all ones
    psllq $63, %xmm1               # sign bit of upper lane set

.loop_pair:
    # load two column indices -> xmm2 (low = col[k], high = col[k+1])
    movq (%r12,%r8,8), %xmm2
    movhpd 8(%r12,%r8,8), %xmm2

    # gather two x values (scalar loads are safe) -> xmm3
    movq %xmm2, %rdx
    movsd (%r14,%rdx,8), %xmm3
    punpckhqdq %xmm2, %xmm2
    movq %xmm2, %rdx
    movsd (%r14,%rdx,8), %xmm4
    unpcklpd %xmm4, %xmm3          # xmm3 = [x[col[k]], x[col[k+1]]]

    # multiply by val pair
    mulpd 0(%r13,%r8,8), %xmm3

    # accumulate horizontally: acc += xmm3[0] + xmm3[1]
    movapd %xmm3, %xmm5
    shufpd $1, %xmm3, %xmm5        # xmm5 = [xmm3[1], xmm3[0]]
    addpd %xmm5, %xmm3
    addpd %xmm3, %xmm8             # xmm8[0] and xmm8[1] both get sum

    add $2, %r8
    dec %rax
    jnz .loop_pair

    # collect total into xmm8[0]
    movsd %xmm8, %xmm9
    shufpd $1, %xmm8, %xmm9
    addsd %xmm9, %xmm8
    jmp .remainder_scalar

.remainder_scalar_pre:
    xorpd %xmm8, %xmm8

.remainder_scalar:
    cmp %r8, %r9
    jle .finish_row

.scalar_loop:
    mov (%r12,%r8,8), %rdx          # rdx = col[k]
    movsd (%r14,%rdx,8), %xmm10     # x[col[k]]
    mulsd (%r13,%r8,8), %xmm10      # val[k] * x[col[k]]
    addsd %xmm10, %xmm8
    inc %r8
    cmp %r8, %r9
    jg .scalar_loop

.finish_row:
    movsd %xmm8, (%r15,%rcx,8)      # y[i] = sum
    inc %rcx
    cmp %rdi, %rcx
    jl .loop_rows
    jmp .done

.empty_row:
    xorpd %xmm8, %xmm8              # y[i] = 0.0
    movsd %xmm8, (%r15,%rcx,8)
    inc %rcx
    cmp %rdi, %rcx
    jl .loop_rows

.done:
    lea -40(%rbp), %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size spmv, .-spmv
