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
    cmpq    %r11, %rdi
    jle     .done                   # if i >= nrows, exit

    # Load rowptr[i] and rowptr[i+1]
    movq    (%r13,%r11,8), %rax     # row_start
    movq    8(%r13,%r11,8), %rdx    # row_end
    subq    %rax, %rdx              # nnz = row_end - row_start

    # Check for empty row
    testq   %rdx, %rdx
    jz      .empty_row

    # Initialize vector accumulator
    vxorpd  %ymm0, %ymm0, %ymm0
    # Initialize scalar accumulator for remainder
    xorpd   %xmm3, %xmm3

.inner_loop:
    cmpq    $4, %rdx
    jl      .remainder

    # Load 4 column indices (col is long*, 8 bytes each)
    vmovdqu (%r14,%rax,8), %ymm1

    # Prepare all-ones mask for gather
    vpcmpeqq %ymm2, %ymm2, %ymm2

    # Gather 4 x values: x[col[k]]
    vpgatherqq %ymm2, (%rbx,%ymm1,8), %ymm2

    # Load 4 val elements (double*, contiguous)
    vmovupd (%r15,%rax,8), %ymm3

    # Multiply and accumulate
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # Advance
    addq    $4, %rax
    subq    $4, %rdx
    jmp     .inner_loop

.remainder:
    testq   %rdx, %rdx
    jz      .horizontal_sum

.scalar_loop:
    movq    (%r14,%rax,8), %rcx     # column index
    movsd   (%rbx,%rcx,8), %xmm4    # x[col]
    mulsd   (%r15,%rax,8), %xmm4    # *= val
    addsd   %xmm4, %xmm3            # scalar accumulator
    incq    %rax
    decq    %rdx
    jnz     .scalar_loop

    # Add scalar sum to low lane of vector accumulator
    vextractf128 $0, %ymm0, %xmm4
    addsd   %xmm3, %xmm4
    vinsertf128 $0, %xmm4, %ymm0, %ymm0

.horizontal_sum:
    # Horizontal sum of YMM0 (4 doubles)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0[0] = sum of 4 elements
    movsd   %xmm0, (%r12,%r11,8)    # y[i] = sum
    jmp     .next_row

.empty_row:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r12,%r11,8)    # y[i] = 0.0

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
