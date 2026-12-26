.section .text
.globl spmv
.type spmv, @function
spmv:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Assign arguments to callee-saved registers for the outer loop
    movq %rdi, %r12          # nrows
    movq %rdx, %r13          # rowptr
    movq %rcx, %r14          # col
    movq %r8,  %r15          # val
    movq %r9,  %r10          # x
    movq 48(%rsp), %r11      # y (7th argument, after 5 pushes)

    # Outer loop over rows i = 0 .. nrows-1 (RBX)
    xorq %rbx, %rbx          # i = 0
.Louter:
    cmpq %r12, %rbx
    jge .Lend_outer

    # Load rowptr[i] and rowptr[i+1]
    movq (%r13, %rbx, 8), %rax       # start index
    movq 8(%r13, %rbx, 8), %rdx      # end index (exclusive)

    # Check for empty row
    cmpq %rdx, %rax
    je .Lempty_row

    # Inner loop over nonzeros in row i
    xorpd %xmm0, %xmm0               # accumulator = 0.0
.Linner:
    cmpq %rdx, %rax
    jge .Lend_inner

    # Load column index
    movq (%r14, %rax, 8), %rcx       # col[j]
    # Load matrix value
    movsd (%r15, %rax, 8), %xmm1     # val[j]
    # Load x[col[j]]
    movsd (%r10, %rcx, 8), %xmm2     # x[col[j]]
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rax
    jmp .Linner

.Lend_inner:
    # Store result to y[i]
    movsd %xmm0, (%r11, %rbx, 8)
    jmp .Lnext_row

.Lempty_row:
    # Empty row: store 0.0
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r11, %rbx, 8)

.Lnext_row:
    incq %rbx
    jmp .Louter

.Lend_outer:
    # Epilogue: restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size spmv, .-spmv
