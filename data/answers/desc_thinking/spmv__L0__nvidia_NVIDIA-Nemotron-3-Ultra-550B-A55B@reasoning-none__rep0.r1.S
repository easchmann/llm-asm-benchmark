#include <immintrin.h>

.globl spmv
.type spmv, @function
spmv:
    # Arguments (System V AMD64 ABI):
    # rdi = nrows (long)
    # rsi = ncols (long)  # unused
    # rdx = rowptr (const long*)
    # rcx = col    (const long*)
    # r8  = val    (const double*)
    # r9  = x      (const double*)
    # [rsp+8] = y (double*)

    pushq %rbp
    movq %rsp, %rbp

    # Save callee-saved registers we will use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r15      # r15 = nrows
    movq %rdx, %r13      # r13 = rowptr
    movq %rcx, %r14      # r14 = col
    movq %r8,  %r12      # r12 = val
    movq %r9,  %rbx      # rbx = x
    movq 16(%rbp), %r11  # r11 = y (from stack)

    testq %r15, %r15
    jle .L_end

    xorq %rax, %rax      # row index i = 0

.L_outer_loop:
    # Check if i >= nrows
    cmpq %r15, %rax
    jge .L_end

    # Load rowptr[i] and rowptr[i+1]
    movq (%r13, %rax, 8), %rcx       # rcx = rowptr[i] (start_k)
    movq 8(%r13, %rax, 8), %rdx      # rdx = rowptr[i+1] (end_k)

    cmpq %rdx, %rcx
    jge .L_row_done                 # Empty row

    xorpd %xmm0, %xmm0              # sum vector = 0

    # Align k to 2 for vectorization
    movq %rcx, %r8
    andq $1, %r8
    testq %r8, %r8
    jz .L_vec_loop_entry

    # Peel first iteration if k is odd
    movq (%r14, %rcx, 8), %r9       # col[k]
    movsd (%r12, %rcx, 8), %xmm1    # val[k]
    mulsd (%rbx, %r9, 8), %xmm1     # val[k] * x[col[k]]
    addsd %xmm1, %xmm0              # sum += ...
    incq %rcx

.L_vec_loop_entry:
    # Vectorized loop: process 2 elements per iteration
    # Check if at least 2 elements remain: rcx + 1 < rdx
    leaq 1(%rcx), %r8
    cmpq %rdx, %r8
    jge .L_scalar_cleanup

.L_vec_loop:
    # Load 2 column indices
    movq (%r14, %rcx, 8), %r9
    movq 8(%r14, %rcx, 8), %r10

    # Load 2 values
    movupd (%r12, %rcx, 8), %xmm1

    # Load 2 x values
    movsd (%rbx, %r9, 8), %xmm2
    movsd (%rbx, %r10, 8), %xmm3
    movlhps %xmm3, %xmm2            # xmm2 = [x[col[k]], x[col[k+1]]]

    # Multiply and accumulate
    mulpd %xmm2, %xmm1
    addpd %xmm1, %xmm0

    addq $2, %rcx
    leaq 1(%rcx), %r8
    cmpq %rdx, %r8
    jl .L_vec_loop

.L_scalar_cleanup:
    # Process last element if odd count
    cmpq %rdx, %rcx
    jge .L_row_done
    movq (%r14, %rcx, 8), %r9
    movsd (%r12, %rcx, 8), %xmm1
    mulsd (%rbx, %r9, 8), %xmm1
    addsd %xmm1, %xmm0

.L_row_done:
    # Horizontal add of xmm0 (sum[0] + sum[1])
    movapd %xmm0, %xmm1
    unpckhpd %xmm0, %xmm1
    addsd %xmm1, %xmm0

    # Store result
    movsd %xmm0, (%r11, %rax, 8)

    incq %rax
    jmp .L_outer_loop

.L_end:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size spmv, .-spmv
