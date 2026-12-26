.section .text
.align 16
.globl spmv
.type spmv, @function
spmv:
.cfi_startproc
    # Load y (7th argument) from stack
    mov 8(%rsp), %r9          # y
    # Save callee-saved register rbx
    push %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16

    # Register assignment:
    # rdi = nrows
    # rsi = rowptr
    # rdx = col
    # rcx = val
    # r8  = x
    # r9  = y
    # r10 = row index i
    # r11 = start index (rowptr[i])
    # rax = end index (rowptr[i+1])
    # rbx = temporary (limit for vector loop, column index in scalar loop)
    # ymm0 = vector accumulator
    # ymm1 = gathered x values / column indices
    # ymm2 = values from val
    # ymm3 = scalar accumulator (xmm3)
    # ymm4 = mask of all ones for gather

    # Initialize mask for gather (all bits set)
    vpcmpeqd %ymm4, %ymm4, %ymm4   # ymm4 = all ones

    xor %r10, %r10            # i = 0

.outer_loop:
    cmp %r10, %rdi
    jge .done

    # Load start and end for row i
    mov (%rsi, %r10, 8), %r11   # start = rowptr[i]
    mov 8(%rsi, %r10, 8), %rax  # end = rowptr[i+1]
    cmp %r11, %rax
    je .empty_row

    vxorpd %ymm0, %ymm0, %ymm0  # zero vector accumulator
    vxorpd %xmm3, %xmm3, %xmm3  # zero scalar accumulator

.vector_loop:
    # Check if at least 4 elements remain (r11 <= rax-4)
    lea -4(%rax), %rbx
    cmp %r11, %rbx
    jl .scalar_loop

    # Load 4 column indices into ymm1
    vmovdqu (%rdx, %r11, 8), %ymm1
    # Gather 4 x values: mask=%ymm4, base=%r8, index=%ymm1, scale=8, dest=%ymm1
    vgatherqpd %ymm4, (%r8, %ymm1, 8), %ymm1
    # Load 4 values from val
    vmovdqu (%rcx, %r11, 8), %ymm2
    # Multiply and accumulate
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    # Advance by 4
    add $4, %r11
    jmp .vector_loop

.scalar_loop:
    cmp %r11, %rax
    jge .end_inner
    # Scalar multiply-accumulate
    mov (%rdx, %r11, 8), %rbx
    movsd (%r8, %rbx, 8), %xmm1
    movsd (%rcx, %r11, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm3
    inc %r11
    jmp .scalar_loop

.end_inner:
    # Horizontal sum of 4 partial sums in ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # Add scalar accumulator
    vaddsd %xmm3, %xmm0, %xmm0
    # Store result
    movsd %xmm0, (%r9, %r10, 8)
    jmp .next_row

.empty_row:
    vxorpd %xmm0, %xmm0, %xmm0
    movsd %xmm0, (%r9, %r10, 8)

.next_row:
    inc %r10
    jmp .outer_loop

.done:
    vzeroupper
    pop %rbx
    .cfi_def_cfa_offset 8
    ret
.cfi_endproc

.size spmv, .-spmv
