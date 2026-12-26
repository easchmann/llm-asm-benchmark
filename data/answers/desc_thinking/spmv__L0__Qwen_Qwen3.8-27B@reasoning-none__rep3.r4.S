    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Args (System V x86-64):
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # [rsp+8] = y  (7th argument, on stack)

    # Load y pointer from stack
    movq 8(%rsp), %r12          # r12 = y (callee-saved, must preserve)

    # Save registers we will clobber (all callee-saved registers we use)
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r11

    # Assign local registers
    movq %rdi, %r13             # r13 = nrows
    movq %rdx, %r14             # r14 = rowptr
    movq %rcx, %r15             # r15 = col
    movq %r8, %rbx              # rbx = val
    movq %r9, %rcx              # rcx = x
    # r12 already holds y

    testq %r13, %r13
    je .Lspmv_done

    xorq %r11, %r11             # r11 = i (row index)

.Lspmv_row_loop:
    leaq (%r14, %r11, 8), %rax
    movq (%rax), %r10              # r10 = rowptr[i]
    movq 8(%rax), %rax             # rax = rowptr[i+1]

    cmpq %rax, %r10
    jge .Lspmv_store_zero

    xorpd %xmm0, %xmm0
    movq %r10, %rsi

.Lspmv_inner_loop:
    movq (%r15, %rsi, 8), %r8
    movsd (%rbx, %rsi, 8), %xmm1
    movsd (%rcx, %r8, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    addq $1, %rsi
    cmpq %rax, %rsi
    jl .Lspmv_inner_loop

    movsd %xmm0, (%r12, %r11, 8)

.Lspmv_next_row:
    addq $1, %r11
    cmpq %r13, %r11
    jl .Lspmv_row_loop
    jmp .Lspmv_done

.Lspmv_store_zero:
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r12, %r11, 8)
    jmp .Lspmv_next_row

.Lspmv_done:
    popq %r11
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size spmv, .-spmv
