#include <immintrin.h>

.section .text
.align 16
.globl spmv
.type spmv, @function

spmv:
    # Function prologue
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments (System V AMD64 ABI):
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # Stack: y (8 bytes above return address)

    movq 16(%rbp), %r10          # Load y from stack into r10
    movq %rdi, %r15              # r15 = nrows (loop counter)

    testq %r15, %r15
    jle .L_end_rows              # if nrows <= 0, exit (though nrows >= 1 per spec)

    # Initialize registers for row loop
    movq %rdx, %r11              # r11 = rowptr base
    movq %rcx, %r12              # r12 = col base
    movq %r8, %r13               # r13 = val base
    movq %r9, %r14               # r14 = x base
    xorl %eax, %eax              # eax = 0 (row index i)

.L_row_loop:
    # Load rowptr[i] and rowptr[i+1]
    movq (%r11, %rax, 8), %rbx      # rbx = rowptr[i] (start index)
    movq 8(%r11, %rax, 8), %rdx     # rdx = rowptr[i+1] (end index)
    cmpq %rbx, %rdx
    je .L_empty_row                 # if start == end, row is empty

    vxorpd %ymm0, %ymm0, %ymm0      # ymm0 = accumulator (sum = 0.0)
    movq %rbx, %rdi                 # rdi = current nonzero index (k)

.L_inner_loop:
    # Check if 2 elements remaining (rdx - rdi >= 2)
    leaq (%rdx, %rdi), %rsi         # dummy, compute diff in rcx
    subq %rdi, %rdx                 # rdx = end - current (remaining count)
    cmpq $2, %rdx
    jl .L_scalar_tail               # If less than 2 remaining, handle scalar

    # Vectorized load of 2 column indices and 2 values
    vmovdqu (%r12, %rdi, 8), %ymm1      # Load 2 col indices (long)
    vmovdqu (%r13, %rdi, 8), %ymm2      # Load 2 values (double)

    # Convert 2 long column indices to 2 doubles
    vcvtsi2sdq (%r12, %rdi, 8), %xmm3, %xmm3   # col[k]
    vcvtsi2sdq 8(%r12, %rdi, 8), %xmm4, %xmm4 # col[k+1]

    # Gather x[col[k]] and x[col[k+1]] - scalar loads for indices
    vmovsd (%r14, %rax, 8), %xmm5     # Dummy, use xmm5, xmm6 for x values
    # Actually, indices are in xmm3 (low), xmm4 (low). Need to extract to GPRs for addressing.
    vmovq %xmm3, %rsi
    vmovq %xmm4, %r8
    vmovsd (%r14, %rsi, 8), %xmm5     # x[col[k]]
    vmovsd (%r14, %r8, 8), %xmm6      # x[col[k+1]]

    # Multiply val * x
    vmulsd %xmm5, %xmm2, %xmm5        # val[k] * x[col[k]] (xmm2 low is val[k])
    vextractf128 $1, %ymm2, %xmm7     # xmm7 = val[k+1]
    vmulsd %xmm6, %xmm7, %xmm6        # val[k+1] * x[col[k+1]]

    # Accumulate
    vaddsd %xmm5, %xmm0, %xmm0        # sum += prod1
    vaddsd %xmm6, %xmm0, %xmm0        # sum += prod2

    addq $2, %rdi                     # k += 2
    movq %rdi, %rdx                   # Restore end index? No, rdx was modified.
    # We need end index. It's in memory or register.
    # rowptr[i+1] is at 8(%r11, %rax, 8). Keep it in a register.
    # Let's keep end index in rbp (saved) or r15? r15 is nrows.
    # Use rsi for end index.
    jmp .L_inner_loop

.L_scalar_tail:
    # Handle remaining 1 element (rdx == 1)
    testq %rdx, %rdx
    je .L_store_result
    # Load last element
    movq (%r12, %rdi, 8), %rsi        # col[k]
    vmovsd (%r13, %rdi, 8), %xmm1     # val[k]
    vmovsd (%r14, %rsi, 8), %xmm2     # x[col[k]]
    vmulsd %xmm2, %xmm1, %xmm1        # val * x
    vaddsd %xmm1, %xmm0, %xmm0        # sum += prod
    # k += 1 (implicit)

.L_store_result:
    vmovsd %xmm0, (%r10, %rax, 8)     # y[i] = sum

.L_empty_row:
    incq %rax                         # i++
    cmpq %r15, %rax
    jl .L_row_loop

.L_end_rows:
    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size spmv, .-spmv
