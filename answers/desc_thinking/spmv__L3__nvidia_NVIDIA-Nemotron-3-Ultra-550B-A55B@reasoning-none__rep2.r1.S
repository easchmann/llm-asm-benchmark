.section .text
.align 16
.globl spmv
.type spmv, @function

spmv:
    # Function prologue: save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments (System V AMD64 ABI):
    # %rdi = nrows
    # %rsi = ncols (unused)
    # %rdx = rowptr
    # %rcx = col
    # %r8  = val
    # %r9  = x
    # Stack: 8(%rsp) = return address, 16(%rsp) = y (7th argument)

    movq 16(%rsp), %r10          # Load y from stack into %r10
    movq %rdi, %r15              # %r15 = nrows (row loop bound)
    movq %rdx, %r11              # %r11 = rowptr base
    movq %rcx, %r12              # %r12 = col base
    movq %r8,  %r13              # %r13 = val base
    movq %r9,  %r14              # %r14 = x base
    xorl %eax, %eax              # %rax = row index i = 0

    testq %r15, %r15
    jle .L_end_rows              # Exit if nrows <= 0 (spec says >=1, but safe)

.L_row_loop:
    # Load rowptr[i] and rowptr[i+1]
    movq (%r11, %rax, 8), %rbx   # %rbx = rowptr[i] (start index k_start)
    movq 8(%r11, %rax, 8), %rbp  # %rbp = rowptr[i+1] (end index k_end)
    cmpq %rbx, %rbp
    je .L_empty_row              # If start == end, row is empty

    vxorpd %ymm0, %ymm0, %ymm0   # Clear accumulator (sum = 0.0) in %xmm0 (low 64 bits of %ymm0)
    movq %rbx, %rdi              # %rdi = current nonzero index k

.L_inner_loop:
    # Calculate remaining elements: rem = k_end - k
    movq %rbp, %rdx
    subq %rdi, %rdx              # %rdx = remaining count
    cmpq $2, %rdx
    jl .L_scalar_tail            # If less than 2 remaining, handle scalar tail

    # --- Vectorized 2-element processing ---
    # Load 2 column indices (long) from col[k] and col[k+1]
    vmovdqu (%r12, %rdi, 8), %xmm1   # Load 2 longs (128 bits) into %xmm1

    # Extract indices to general purpose registers for addressing x vector
    vmovq %xmm1, %rsi              # %rsi = col[k] (low 64 bits of %xmm1)
    vpextrq $1, %xmm1, %r8         # %r8  = col[k+1] (high 64 bits of %xmm1)

    # Load 2 values (double) from val[k] and val[k+1]
    vmovupd (%r13, %rdi, 8), %xmm2 # Load 2 doubles (128 bits) into %xmm2

    # Load x[col[k]] and x[col[k+1]]
    vmovsd (%r14, %rsi, 8), %xmm3  # %xmm3 = x[col[k]]
    vmovsd (%r14, %r8, 8), %xmm4   # %xmm4 = x[col[k+1]]

    # Multiply val * x
    vmulpd %xmm3, %xmm2, %xmm2     # %xmm2 = [val[k]*x[col[k]], val[k+1]*x[col[k+1]]]

    # Horizontal add of the two products in %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2    # %xmm2[0] = sum of two products
    vaddsd %xmm2, %xmm0, %xmm0     # Accumulate into sum

    addq $2, %rdi                  # k += 2
    jmp .L_inner_loop

.L_scalar_tail:
    # Handle remaining 1 element (if rem == 1)
    testq %rdx, %rdx
    je .L_store_result
    movq (%r12, %rdi, 8), %rsi     # col[k]
    vmovsd (%r13, %rdi, 8), %xmm1  # val[k]
    vmovsd (%r14, %rsi, 8), %xmm2  # x[col[k]]
    vmulsd %xmm2, %xmm1, %xmm1     # val[k] * x[col[k]]
    vaddsd %xmm1, %xmm0, %xmm0     # sum += prod

.L_store_result:
    vmovsd %xmm0, (%r10, %rax, 8)  # y[i] = sum

.L_empty_row:
    incq %rax                      # i++
    cmpq %r15, %rax
    jl .L_row_loop

.L_end_rows:
    # Epilogue: restore registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size spmv, .-spmv
