.section .text
.globl spmv
.type spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
spmv:
    # Load 7th argument (y) before pushing registers
    movq    8(%rsp), %r10           # y

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers for safekeeping
    movq    %rdi, %r12              # nrows
    movq    %rdx, %r13              # rowptr
    movq    %rcx, %r14              # col
    movq    %r8,  %r15              # val
    # %r9 = x (keep in caller-saved register)
    # %r10 = y (already loaded)

    xorq    %rax, %rax              # i = 0 (row index)

.loop_rows:
    cmpq    %r12, %rax
    jge     .end_rows               # if i >= nrows, exit

    # Load row pointers: start = rowptr[i], end = rowptr[i+1]
    movq    (%r13, %rax, 8), %rbx   # start
    movq    8(%r13, %rax, 8), %rcx  # end

    # Check for empty row
    cmpq    %rbx, %rcx
    je      .empty_row

    # Initialize accumulator to 0.0
    xorpd   %xmm0, %xmm0

    # Inner loop over non-zero elements in row i
    movq    %rbx, %r11              # k = start

.loop_inner:
    cmpq    %rcx, %r11
    jge     .end_inner              # if k >= end, break

    # Load column index and value
    movq    (%r14, %r11, 8), %rsi   # col[k]
    movsd   (%r15, %r11, 8), %xmm1  # val[k]

    # Load x[col[k]]
    movsd   (%r9, %rsi, 8), %xmm2

    # Multiply and accumulate
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r11                    # k++
    jmp     .loop_inner

.end_inner:
    # Store result y[i] = sum
    movsd   %xmm0, (%r10, %rax, 8)
    jmp     .next_row

.empty_row:
    # Empty row: y[i] = 0.0
    movq    $0, %rdx
    movq    %rdx, (%r10, %rax, 8)

.next_row:
    incq    %rax                    # i++
    jmp     .loop_rows

.end_rows:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size spmv, .-spmv
