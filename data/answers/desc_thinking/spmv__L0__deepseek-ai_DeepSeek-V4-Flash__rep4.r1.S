.globl spmv
.type spmv, @function
.text

spmv:
    # Register usage:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # 16(%rsp) = y after prologue

    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    movq %rdi, %r12          # r12 = nrows
    movq %rdx, %r13          # r13 = rowptr
    movq %rcx, %r14          # r14 = col
    movq %r8, %r15           # r15 = val
    movq %r9, %rbx           # rbx = x
    movq 16(%rbp), %r10      # r10 = y

    xorl %r11d, %r11d        # r11 = row index i = 0

.row_loop:
    cmpq %r12, %r11
    jge .done

    movq (%r13,%r11,8), %rcx # rcx = rowptr[i]
    movq 8(%r13,%r11,8), %rdx # rdx = rowptr[i+1]
    
    # Initialize sum to 0
    pxor %xmm0, %xmm0        # accumulate partial sums
    
    # Check if row is empty
    cmpq %rdx, %rcx
    je .empty_row

    # Main loop: process elements
.loop:
    # Load value
    movsd (%r15,%rcx,8), %xmm1
    # Load column index
    movq (%r14,%rcx,8), %rax
    # Multiply by x[col]
    mulsd (%rbx,%rax,8), %xmm1
    # Add to sum
    addsd %xmm1, %xmm0
    
    incq %rcx
    cmpq %rdx, %rcx
    jl .loop

.store_result:
    movsd %xmm0, (%r10,%r11,8)
    jmp .next_row

.empty_row:
    pxor %xmm0, %xmm0
    movsd %xmm0, (%r10,%r11,8)

.next_row:
    incq %r11
    jmp .row_loop

.done:
    # Restore stack and return
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size spmv, .-spmv
