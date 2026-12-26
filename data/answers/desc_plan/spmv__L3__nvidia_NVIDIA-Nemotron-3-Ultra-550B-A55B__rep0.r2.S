.section .text
.arch haswell
.globl spmv
.type spmv, @function
spmv:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Argument registers (System V AMD64 ABI):
    # RDI = nrows, RSI = ncols (unused), RDX = rowptr, RCX = col, R8 = val, R9 = x
    # 7th argument (y) is on stack at 8(%rsp) at entry. After 5 pushes (40 bytes), it is at 48(%rsp).
    movq    %rdi, %rbx            # rbx = nrows (callee-saved)
    movq    %rdx, %r12            # r12 = rowptr
    movq    %rcx, %r13            # r13 = col
    movq    %r8,  %r14            # r14 = val
    movq    %r9,  %r15            # r15 = x
    movq    48(%rsp), %r10        # r10 = y
    xorq    %rdi, %rdi            # rdi = row index i = 0

.outer_loop:
    cmpq    %rbx, %rdi
    jge     .outer_done

    # Load row boundaries
    movq    (%r12, %rdi, 8), %r11     # r11 = rowptr[i] (row_start)
    movq    8(%r12, %rdi, 8), %rcx    # rcx = rowptr[i+1] (row_end)
    subq    %r11, %rcx                # rcx = count = row_end - row_start
    testq   %rcx, %rcx
    je      .empty_row

    # Non-empty row: initialize accumulators
    vxorpd  %ymm0, %ymm0, %ymm0       # vector accumulator = 0
    vxorpd  %xmm5, %xmm5, %xmm5       # scalar accumulator = 0

    # Set up pointers into col and val arrays
    leaq    (%r13, %r11, 8), %rsi     # rsi = col_ptr = col + row_start*8
    leaq    (%r14, %r11, 8), %r8      # r8  = val_ptr = val + row_start*8

.vec_loop:
    cmpq    $4, %rcx
    jl      .scalar_cleanup

    # Load 4 column indices (64-bit each) -> ymm1
    vmovdqu (%rsi), %ymm1
    # Load 4 values (double) -> ymm2
    vmovupd (%r8), %ymm2
    # Gather 4 elements from x using indices in ymm1 (scale 8) -> ymm3
    vgatherqpd (%r15, %ymm1, 8), %ymm3
    # Multiply values by gathered x elements
    vmulpd  %ymm3, %ymm2, %ymm2
    # Accumulate
    vaddpd  %ymm2, %ymm0, %ymm0

    # Advance pointers by 4 elements (32 bytes)
    addq    $32, %rsi
    addq    $32, %r8
    subq    $4, %rcx
    jmp     .vec_loop

.scalar_cleanup:
    testq   %rcx, %rcx
    je      .horizontal_sum

.scalar_loop:
    # Load index and value
    movq    (%rsi), %r11
    movsd   (%r8), %xmm4
    # Load x[index]
    movsd   (%r15, %r11, 8), %xmm3
    # Multiply and accumulate
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm5
    # Advance
    addq    $8, %rsi
    addq    $8, %r8
    decq    %rcx
    jnz     .scalar_loop

.horizontal_sum:
    # Reduce ymm0 (4 doubles) to a single double in xmm0
    vextractf128 $1, %ymm0, %xmm1     # high 128 bits -> xmm1
    vaddpd  %xmm1, %xmm0, %xmm0       # add low and high halves
    vhaddpd %xmm0, %xmm0, %xmm0       # horizontal add -> sum in low 64 bits of xmm0
    # Add scalar cleanup sum
    addsd   %xmm5, %xmm0
    # Store result to y[i]
    movsd   %xmm0, (%r10, %rdi, 8)
    jmp     .next_row

.empty_row:
    # Empty row: y[i] = 0
    vxorpd  %xmm0, %xmm0, %xmm0
    movsd   %xmm0, (%r10, %rdi, 8)

.next_row:
    incq    %rdi
    jmp     .outer_loop

.outer_done:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size spmv, .-spmv
