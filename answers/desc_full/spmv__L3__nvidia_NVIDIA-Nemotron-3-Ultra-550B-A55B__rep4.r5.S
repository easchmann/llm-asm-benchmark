.section .text
.align 16
.globl spmv
.type spmv, @function
spmv:
.cfi_startproc
    # Load 7th argument (y) from stack before pushing anything
    mov 8(%rsp), %r10          # y
    # Save callee-saved register rbx
    push %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16

    # Register assignment (System V ABI):
    # rdi = nrows
    # rsi = ncols (unused, free as scratch)
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # r10 = y
    # r11 = row index i
    # rbx = start index (rowptr[i])
    # rax = end index (rowptr[i+1])
    # ymm0 = vector accumulator (4 partial sums)
    # ymm1 = column indices for gather
    # ymm2 = values from val
    # ymm3 = scalar accumulator (xmm3)
    # ymm4 = gathered x values / mask for gather

    xor %r11, %r11            # i = 0

.outer_loop:
    cmp %r11, %rdi
    jge .done

    # Load start and end for row i
    mov (%rdx, %r11, 8), %rbx   # start = rowptr[i]
    mov 8(%rdx, %r11, 8), %rax  # end = rowptr[i+1]
    cmp %rbx, %rax
    je .empty_row

    vxorpd %ymm0, %ymm0, %ymm0  # zero vector accumulator
    vxorpd %xmm3, %xmm3, %xmm3  # zero scalar accumulator

.vector_loop:
    # Check if at least 4 elements remain (rbx <= rax-4)
    lea -4(%rax), %rsi          # limit = end - 4
    cmp %rbx, %rsi
    jl .scalar_loop

    # Load 4 column indices into ymm1
    vmovdqu (%rcx, %rbx, 8), %ymm1
    # Set mask in ymm4 (all ones) for gather
    vpcmpeqd %ymm4, %ymm4, %ymm4
    # Gather 4 x values: base=%r9, index=%ymm1, scale=8, mask from ymm4, dest=ymm4
    vgatherqpd (%r9, %ymm1, 8), %ymm1, %ymm4
    # Load 4 values from val
    vmovdqu (%r8, %rbx, 8), %ymm2
    # Multiply and accumulate
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    # Advance by 4
    add $4, %rbx
    jmp .vector_loop

.scalar_loop:
    cmp %rbx, %rax
    jge .end_inner
    # Scalar multiply-accumulate
    mov (%rcx, %rbx, 8), %rsi   # column index
    movsd (%r9, %rsi, 8), %xmm1 # x[col]
    movsd (%r8, %rbx, 8), %xmm2 # val
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm3
    inc %rbx
    jmp .scalar_loop

.end_inner:
    # Horizontal sum of 4 partial sums in ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # Add scalar accumulator
    vaddsd %xmm3, %xmm0, %xmm0
    # Store result
    movsd %xmm0, (%r10, %r11, 8)
    jmp .next_row

.empty_row:
    vxorpd %xmm0, %xmm0, %xmm0
    movsd %xmm0, (%r10, %r11, 8)

.next_row:
    inc %r11
    jmp .outer_loop

.done:
    vzeroupper
    pop %rbx
    .cfi_def_cfa_offset 8
    ret
.cfi_endproc

.size spmv, .-spmv
