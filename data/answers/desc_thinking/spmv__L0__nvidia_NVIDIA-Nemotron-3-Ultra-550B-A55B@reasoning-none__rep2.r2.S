.section .text
.globl spmv
.type spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
# RDI = nrows, RSI = ncols, RDX = rowptr, RCX = col, R8 = val, R9 = x
# [RSP+8] = y (after return address)

spmv:
    # Save callee-saved registers we will use
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments into callee-saved registers
    movq    %rdi, %r12      # r12 = nrows
    movq    %rdx, %r13      # r13 = rowptr
    movq    %rcx, %r14      # r14 = col
    movq    %r8,  %r15      # r15 = val
    movq    %r9,  %rbp      # rbp = x
    # y is the 7th argument. On entry, stack is: ret_addr, y_ptr.
    # After 6 pushes (48 bytes), y_ptr is at 48+8 = 56(%rsp).
    movq    56(%rsp), %rbx  # rbx = y

    # nrows >= 1 per spec
    testq   %r12, %r12
    jle     .L_done

    xorq    %rax, %rax      # rax = i (row index)

.L_outer_loop:
    # Load row start and end pointers
    movq    (%r13,%rax,8), %rdi       # rdi = rowptr[i]
    movq    8(%r13,%rax,8), %rsi      # rsi = rowptr[i+1]

    # Row length
    movq    %rsi, %rcx
    subq    %rdi, %rcx                # rcx = row length (end - start)
    je      .L_empty_row              # if length == 0

    # Initialize accumulator
    vxorpd  %xmm1, %xmm1, %xmm1       # xmm1 = sum = 0.0

    # Use rdi as running index k
    movq    %rdi, %rdi                # rdi = k (start index)

    # Check if we can vectorize (length >= 2)
    cmpq    $2, %rcx
    jl      .L_scalar_cleanup         # length 1 -> scalar

    # Vectorized loop: process 2 doubles per iteration
    # We process pairs until < 2 remain
    .L_vector_loop:
        # Load col[k], col[k+1]
        movq    (%r14,%rdi,8), %rdx       # rdx = col[k]
        movq    8(%r14,%rdi,8), %r8       # r8  = col[k+1]

        # Load x[col[k]], x[col[k+1]]
        vmovsd  (%rbp,%rdx,8), %xmm2      # xmm2 = x[col[k]]
        vmovsd  (%rbp,%r8,8),  %xmm3      # xmm3 = x[col[k+1]]

        # Load val[k], val[k+1]
        vmovsd  (%r15,%rdi,8), %xmm4      # xmm4 = val[k]
        vmovsd  8(%r15,%rdi,8), %xmm5     # xmm5 = val[k+1]

        # Multiply
        vmulsd  %xmm2, %xmm4, %xmm2       # xmm2 = val[k] * x[col[k]]
        vmulsd  %xmm3, %xmm5, %xmm3       # xmm3 = val[k+1] * x[col[k+1]]

        # Accumulate
        vaddsd  %xmm2, %xmm1, %xmm1       # sum += ...

        # Add second product to sum
        vaddsd  %xmm3, %xmm1, %xmm1

        addq    $2, %rdi                  # k += 2
        subq    $2, %rcx                  # remaining -= 2
        jne     .L_vector_loop            # if remaining != 0 (handles >=2, but we only enter if >=2 initially)
        # Wait: jne loops if rcx != 0. If length was even, rcx becomes 0 -> exit.
        # If length was odd, rcx becomes 1 -> exit loop, fall through to scalar cleanup.
        # But the loop condition `jne` at bottom with `subq $2, %rcx` works correctly.
        # However, we must ensure we don't run loop if rcx < 2 initially.
        # The `cmpq $2, %rcx / jl` above handles that.

    # If rcx == 1 here, process last element
    testq   %rcx, %rcx
    je      .L_store_result

.L_scalar_cleanup:
    # Process single element at index rdi
    movq    (%r14,%rdi,8), %rdx           # rdx = col[k]
    vmovsd  (%rbp,%rdx,8), %xmm2          # xmm2 = x[col[k]]
    vmovsd  (%r15,%rdi,8), %xmm3          # xmm3 = val[k]
    vmulsd  %xmm2, %xmm3, %xmm2           # xmm2 = val[k] * x[col[k]]
    vaddsd  %xmm2, %xmm1, %xmm1           # sum += ...

.L_store_result:
    vmovsd  %xmm1, (%rbx,%rax,8)          # y[i] = sum

.L_next_row:
    incq    %rax
    cmpq    %r12, %rax
    jne     .L_outer_loop

.L_empty_row:
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%rbx,%rax,8)          # y[i] = 0.0
    jmp     .L_next_row

.L_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spmv, .-spmv
