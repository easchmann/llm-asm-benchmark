/*
 * spmv: Sparse Matrix-Vector multiplication
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * y = M * x
 */

    .text
    .globl spmv
    .type spmv, @function
spmv:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save y pointer from stack to %r11
    movq    8(%rsp), %r11       # r11 = y pointer (from [rsp+8] before pushes)

    # r14 = row loop counter i, starting at 0
    xorl    %r14d, %r14d

    # Outer loop: for i = 0 to nrows-1
row_loop:
    cmpq    %rdi, %r14
    jge     done

    # Load start = rowptr[i] and end = rowptr[i+1]
    # rowptr is in %rdx, each element is 8 bytes (long)
    movq    (%rdx, %r14, 8), %r12    # r12 = rowptr[i]
    movq    8(%rdx, %r14, 8), %r13   # r13 = rowptr[i+1]

    # If row is empty, y[i] = 0.0
    cmpq    %r12, %r13
    je      store_zero

    # Initialize accumulators
    # %ymm0: vector accumulator (zero)
    vzeroall %ymm0
    # %xmm4: scalar accumulator (zero)
    vpxor   %xmm4, %xmm4, %xmm4

    # k = start
    movq    %r12, %rbp

    # Scalar alignment loop: process elements until rbp is multiple of 4
align_loop:
    cmpq    %r13, %rbp
    jge     remainder_loop
    testl   $3, %ebp
    jz      vector_loop

    # Process one scalar element
    movq    (%rcx, %rbp, 8), %r10    # r10 = col[k]
    movsd   (%r9, %r10, 8), %xmm5    # xmm5 = x[col[k]]
    movsd   (%r8, %rbp, 8), %xmm6    # xmm6 = val[k]
    vmulsd  %xmm5, %xmm6, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm4
    incq    %rbp
    jmp     align_loop

    # Vector loop: process 4 elements at a time
vector_loop:
    cmpq    %r13, %rbp
    subq    %rbp, %r13
    cmpq    $4, %r13
    jl      remainder_loop

    # Load 4 column indices from col[rbp..rbp+3]
    vmovdqu (%rcx, %rbp, 8), %ymm4   # ymm4 = [col[k], col[k+1], col[k+2], col[k+3]]

    # Gather x values using vgatherqpd
    vgatherqpd (%r9), %ymm4, %ymm5   # ymm5 = [x[col[k]], x[col[k+1]], x[col[k+2]], x[col[k+3]]]

    # Load 4 values from val[rbp..rbp+3]
    vmovupd (%r8, %rbp, 8), %ymm6    # ymm6 = [val[k], val[k+1], val[k+2], val[k+3]]

    # Multiply
    vmulpd  %ymm5, %ymm6, %ymm7

    # Accumulate
    vaddpd  %ymm0, %ymm7, %ymm0

    # Advance k by 4
    addq    $4, %rbp
    jmp     vector_loop

    # Remainder loop: process remaining 1-3 elements scalarly
remainder_loop:
    cmpq    %r13, %rbp
    jge     reduce_accumulator

    # Process one scalar element
    movq    (%rcx, %rbp, 8), %r10    # r10 = col[k]
    movsd   (%r9, %r10, 8), %xmm5    # xmm5 = x[col[k]]
    movsd   (%r8, %rbp, 8), %xmm6    # xmm6 = val[k]
    vmulsd  %xmm5, %xmm6, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm4
    incq    %rbp
    jmp     remainder_loop

    # Reduce vector accumulator %ymm0 to scalar
reduce_accumulator:
    # ymm0 has [a, b, c, d]
    # Extract high 128 bits
    vextractf128 $1, %ymm0, %xmm5    # xmm5 = [c, d]
    # Add low and high
    vaddpd  %xmm0, %xmm5, %xmm5      # xmm5 = [a+c, b+d]
    # Horizontal add within xmm5
    vhaddpd %xmm5, %xmm5, %xmm5      # xmm5 = [a+b+c+d, a+b+c+d]
    # Move to scalar
    vextractf128 $0, %xmm5, %xmm5    # xmm5 = [total, total] (actually this is redundant)
    # Actually vhaddpd already gave us the sum in both lanes
    # Use low double
    movsd   %xmm5, %xmm5             # ensure low double

    # Add scalar remainder
    vaddsd  %xmm5, %xmm4, %xmm5      # xmm5 = total

    # Store to y[i]
    movsd   %xmm5, (%r11, %r14, 8)

    # Next row
    incq    %r14
    jmp     row_loop

    # Store zero for empty row
store_zero:
    vpxor   %xmm5, %xmm5, %xmm5
    movsd   %xmm5, (%r11, %r14, 8)

    incq    %r14
    jmp     row_loop

done:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret
    .size spmv, .-spmv
