    .text
    .globl spmv
    .type spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
#
# System V AMD64 ABI argument passing:
# %rdi = nrows
# %rsi = ncols
# %rdx = rowptr
# %rcx = col
# %r8  = val
# %r9  = x
# 7th argument (y) is on the stack at 8(%rsp)

spmv:
    # Save callee-saved registers we will use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    # %rsp is now at original_rsp - 32

    # Load y pointer from stack (7th argument)
    # Original %rsp was at current %rsp + 32
    # So 7th arg is at original %rsp + 8 = current %rsp + 32 + 8 = current %rsp + 40
    movq 40(%rsp), %r14        # %r14 = y pointer

    # %rax = i (current row index)
    xorl %eax, %eax

    # %rdi = nrows (already loaded)
    # %rdx = rowptr (already loaded)
    # %rcx = col (already loaded)
    # %r8  = val (already loaded)
    # %r9  = x (already loaded)

.spmpv_outer:
    # Compare i with nrows
    cmpq %rdi, %rax
    jge .spmpv_done

    # Load rowptr[i] and rowptr[i+1]
    # rowptr is in %rdx, each element is 8 bytes
    movq (%rdx, %rax, 8), %rbx       # %rbx = rowptr[i]
    leaq 8(%rdx, %rax, 8), %r12      # %r12 = &rowptr[i+1]
    movq (%r12), %r12                # %r12 = rowptr[i+1]

    # Initialize s = 0.0
    xorpd %xmm0, %xmm0

    # If the row is empty, s remains 0
    cmpq %rbx, %r12
    je .spmpv_store_y

    # Inner loop: k from rowptr[i] to rowptr[i+1]-1
    movq %rbx, %r13                   # %r13 = k = rowptr[i]

.spmpv_inner_loop:
    # Load col[k]
    movq (%rcx, %r13, 8), %r11       # %r11 = col[k]

    # Load x[col[k]]
    movsd (%r9, %r11, 8), %xmm1      # %xmm1 = x[col[k]]

    # Load val[k]
    movsd (%r8, %r13, 8), %xmm2      # %xmm2 = val[k]

    # Multiply and accumulate
    mulsd %xmm2, %xmm1                # %xmm1 = val[k] * x[col[k]]
    addsd %xmm1, %xmm0                # %xmm0 += val[k] * x[col[k]]

    # Increment k
    incq %r13

    # Check if k < rowptr[i+1]
    cmpq %r12, %r13
    jl .spmpv_inner_loop

.spmpv_store_y:
    # y[i] = s
    # y pointer is in %r14
    movsd %xmm0, (%r14, %rax, 8)

    # Increment i
    incq %rax

    jmp .spmpv_outer

.spmpv_done:
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size spmv, .-spmv
