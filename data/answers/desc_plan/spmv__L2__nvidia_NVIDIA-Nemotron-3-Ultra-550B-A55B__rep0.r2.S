.section .text
.align 16
.globl spmv
.type spmv, @function

spmv:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load 7th argument (y) from stack: after 5 pushes + return address = 48 bytes
    movq    48(%rsp), %r12          # y

    # Copy arguments to callee-saved registers
    movq    %rdx, %r13              # rowptr
    movq    %rcx, %r14              # col
    movq    %r8,  %r15              # val
    movq    %r9,  %rbx              # x

    # nrows stays in %rdi (loop limit)
    # Row index i in %r11
    xorq    %r11, %r11              # i = 0

.row_loop:
    cmpq    %rdi, %r11              # compare nrows with i
    jge     .done                   # if i >= nrows, exit

    # Load rowptr[i] and rowptr[i+1]
    movq    (%r13,%r11,8), %rax     # row_start
    movq    8(%r13,%r11,8), %rdx    # row_end

    # Initialize scalar accumulator
    xorpd   %xmm0, %xmm0            # sum = 0.0

    # Check for empty row
    cmpq    %rax, %rdx
    jle     .store_result           # if row_start >= row_end, skip inner loop

.inner_loop:
    # Load column index
    movq    (%r14,%rax,8), %rcx     # col[k]
    # Load x[col[k]]
    movsd   (%rbx,%rcx,8), %xmm1
    # Multiply by val[k]
    mulsd   (%r15,%rax,8), %xmm1
    # Accumulate
    addsd   %xmm1, %xmm0

    # Advance to next nonzero
    incq    %rax
    cmpq    %rax, %rdx
    jg      .inner_loop             # continue while rax < row_end

.store_result:
    # Store result to y[i]
    movsd   %xmm0, (%r12,%r11,8)

.next_row:
    incq    %r11
    jmp     .row_loop

.done:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size spmv, .-spmv
