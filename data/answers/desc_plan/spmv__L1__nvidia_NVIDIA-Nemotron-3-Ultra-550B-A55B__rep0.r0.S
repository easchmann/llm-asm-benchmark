.section .text
.globl spmv
.type spmv, @function
spmv:
    # Prologue: save callee-saved registers
    push %rbx
    push %r12

    # Load 7th argument (y) from stack into R12.
    # At entry: 0(%rsp) = return address, 8(%rsp) = y.
    # After two pushes (16 bytes), y is at 24(%rsp).
    mov 24(%rsp), %r12

    # Row index i = 0
    xor %rbx, %rbx

.Louter:
    # Check if i >= nrows (RDI)
    cmp %rdi, %rbx
    jge .Lend_outer

    # Load rowptr[i] (start) and rowptr[i+1] (end)
    mov (%rdx, %rbx, 8), %rax      # start = rowptr[i]
    mov 8(%rdx, %rbx, 8), %r11     # end   = rowptr[i+1]

    # Zero accumulator (XMM0)
    xorpd %xmm0, %xmm0

    # If start >= end, row is empty -> skip inner loop
    cmp %r11, %rax
    jge .Lstore

.Linner:
    # Load column index col[k] into R10
    mov (%rcx, %rax, 8), %r10

    # Load matrix value val[k] into XMM1
    movsd (%r8, %rax, 8), %xmm1

    # Load vector element x[col[k]] into XMM2
    movsd (%r9, %r10, 8), %xmm2

    # Multiply val[k] * x[col[k]] and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    # Increment k (RAX)
    inc %rax

    # Loop while k < end (R11)
    cmp %r11, %rax
    jl .Linner

.Lstore:
    # Store result y[i] = accumulator
    movsd %xmm0, (%r12, %rbx, 8)

    # Next row
    inc %rbx
    jmp .Louter

.Lend_outer:
    # Epilogue: restore callee-saved registers and return
    pop %r12
    pop %rbx
    ret

.size spmv, .-spmv
