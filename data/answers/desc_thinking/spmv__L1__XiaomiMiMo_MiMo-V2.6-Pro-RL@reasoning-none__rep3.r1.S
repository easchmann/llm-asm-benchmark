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
    andq $-32, %rsp                 # align stack for AVX loads/stores (optional but harmless)
    sub $32, %rsp                   # scratch space (optional)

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

    movq $0, %xmm8                  # acc = 0.0

    mov %r9, %rax
    sub %r8, %rax                   # rax = len
    mov %rax, %rdx
    shr $2, %rdx                    # rdx = len/4
    jz .remainder_scalar

    # ymm8 = accumulator (4 doubles)
    vpxor %ymm8, %ymm8, %ymm8

.loop_vec:
    # gather x[col[k..k+3]]
    vmovq (%r12,%r8,8), %xmm10
    vmovhpd 8(%r12,%r8,8), %xmm10, %xmm10
    vpinsrq $2, 16(%r12,%r8,8), %xmm10, %xmm11
    vpinsrq $3, 24(%r12,%r8,8), %xmm11, %xmm11
    vinserti128 $1, %xmm11, %ymm10, %ymm10

    vpxor %ymm12, %ymm12, %ymm12
    vpgatherqq %ymm12, (%r14,%ymm10,8), %ymm11

    vmulpd 0(%r13,%r8,8), %ymm11, %ymm11
    vaddpd %ymm11, %ymm8, %ymm8

    add $4, %r8
    dec %rdx
    jnz .loop_vec

    # horizontal sum ymm8 -> xmm8
    vextracti128 $1, %ymm8, %xmm9
    vaddpd %xmm9, %xmm8, %xmm8
    vmovhlps %xmm8, %xmm8, %xmm9
    vaddsd %xmm9, %xmm8, %xmm8

.remainder_scalar:
    cmp %r8, %r9
    jle .finish_row

.scalar_loop:
    mov (%r12,%r8,8), %rdx          # rdx = col[k]
    vmovsd (%r14,%rdx,8), %xmm10    # x[col[k]]
    vmulsd (%r13,%r8,8), %xmm10, %xmm10  # val[k] * x[col[k]]
    vaddsd %xmm10, %xmm8, %xmm8
    inc %r8
    cmp %r8, %r9
    jg .scalar_loop

.finish_row:
    vmovsd %xmm8, (%r15,%rcx,8)     # y[i] = sum
    inc %rcx
    cmp %rdi, %rcx
    jl .loop_rows
    jmp .done

.empty_row:
    vpxord %xmm8, %xmm8, %xmm8      # y[i] = 0.0
    vmovsd %xmm8, (%r15,%rcx,8)
    inc %rcx
    cmp %rdi, %rcx
    jl .loop_rows

.done:
    lea -40(%rbp), %rsp             # restore rsp (5 pushes after rbp)
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size spmv, .-spmv
