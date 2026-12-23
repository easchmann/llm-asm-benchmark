#include <linux/unistd.h>

.section .text
.global spmv
.type spmv, @function
spmv:
    .cfi_startproc
    # Save callee-saved registers
    pushq %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16
    pushq %r12
    .cfi_def_cfa_offset 24
    .cfi_offset %r12, -24
    pushq %r13
    .cfi_def_cfa_offset 32
    .cfi_offset %r13, -32
    pushq %r14
    .cfi_def_cfa_offset 40
    .cfi_offset %r14, -40
    pushq %r15
    .cfi_def_cfa_offset 48
    .cfi_offset %r15, -48

    # Argument registers:
    # rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val, r9 = x
    # 7th argument y is on stack at 8(%rsp) at entry.
    # After 5 pushes, y is at 48(%rsp).

    movq %rdi, %rbx          # rbx = nrows
    movq %rdx, %r12          # r12 = rowptr
    movq %rcx, %r13          # r13 = col
    movq %r8, %r14           # r14 = val
    movq %r9, %r15           # r15 = x
    movq 48(%rsp), %r10      # r10 = y

    xorq %rax, %rax          # row index i = 0

.outer_loop:
    cmpq %rax, %rbx
    jge .outer_done

    # Load rowptr[i] and rowptr[i+1]
    movq (%r12,%rax,8), %rsi     # rsi = start = rowptr[i]
    movq 8(%r12,%rax,8), %rdi    # rdi = end = rowptr[i+1]

    xorpd %xmm0, %xmm0           # sum = 0.0

    cmpq %rsi, %rdi
    jle .inner_done              # empty row

.inner_loop:
    # Load column index
    movq (%r13,%rsi,8), %rcx     # rcx = col[k]
    # Load value
    movsd (%r14,%rsi,8), %xmm1   # xmm1 = val[k]
    # Load x[col_idx]
    movsd (%r15,%rcx,8), %xmm2   # xmm2 = x[col_idx]
    # Multiply
    mulsd %xmm2, %xmm1
    # Accumulate
    addsd %xmm1, %xmm0

    incq %rsi                    # k++
    cmpq %rsi, %rdi
    jne .inner_loop

.inner_done:
    # Store result
    movsd %xmm0, (%r10,%rax,8)   # y[i] = sum

    incq %rax                    # i++
    jmp .outer_loop

.outer_done:
    # Restore callee-saved registers
    popq %r15
    .cfi_def_cfa_offset 40
    popq %r14
    .cfi_def_cfa_offset 32
    popq %r13
    .cfi_def_cfa_offset 24
    popq %r12
    .cfi_def_cfa_offset 16
    popq %rbx
    .cfi_def_cfa_offset 8
    ret
    .cfi_endproc
.size spmv, .-spmv
