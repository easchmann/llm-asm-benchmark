.section .text
.globl spmv
.type spmv, @function
spmv:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbp          # nrows
    movq %rdx, %r12          # rowptr
    movq %rcx, %r13          # col
    movq %r8, %r14           # val
    movq %r9, %r15           # x
    movq 56(%rsp), %rbx      # y

    xorl %edi, %edi          # i = 0
.row_loop:
    cmpq %rbp, %rdi
    jge .done

    # start = rowptr[i], end = rowptr[i+1]
    movq (%r12,%rdi,8), %rax
    movq 8(%r12,%rdi,8), %r10

    xorpd %xmm0, %xmm0       # sum = 0.0

    cmpq %rax, %r10
    jbe .store_row           # if start >= end, skip inner loop

    movq %rax, %r11          # k = start
.inner_loop:
    movsd (%r14,%r11,8), %xmm1   # val[k]
    movq (%r13,%r11,8), %r8      # col[k]
    shlq $3, %r8
    movsd (%r15,%r8), %xmm2      # x[col[k]]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %r11
    cmpq %r10, %r11
    jl .inner_loop

.store_row:
    movsd %xmm0, (%rbx,%rdi,8)   # y[i] = sum
    incq %rdi
    jmp .row_loop

.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size spmv, .-spmv
.section .note.GNU-stack,"",@progbits
