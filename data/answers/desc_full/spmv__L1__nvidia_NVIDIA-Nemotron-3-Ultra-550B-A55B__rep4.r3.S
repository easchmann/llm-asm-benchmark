.globl spmv
.type spmv, @function
spmv:
.cfi_startproc
    # Prologue: save callee-saved register rbx
    pushq   %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16

    # Load arguments:
    # rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col, r8 = val, r9 = x
    # 7th argument y is on stack at 16(%rsp) after push (return address at 8(%rsp), saved rbx at (%rsp))
    movq    16(%rsp), %r10          # r10 = y
    movq    %rdi, %r11              # r11 = rows left (nrows)
    xorl    %esi, %esi              # rsi = row index i = 0

    # Prepare mask register for gather (all ones for qword elements)
    vpcmpeqq %ymm5, %ymm5, %ymm5    # ymm5 = 0xFFFFFFFFFFFFFFFF...

.loop_row:
    testq   %r11, %r11
    jz      .done
    decq    %r11

    # Load rowptr[i] and rowptr[i+1]
    movq    (%rdx, %rsi, 8), %rax   # rax = start = rowptr[i]
    movq    8(%rdx, %rsi, 8), %rbx  # rbx = end = rowptr[i+1]

    cmpq    %rax, %rbx
    je      .zero_row

    # Vector accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

.loop_vec:
    # Check if at least 4 elements remain
    leaq    4(%rax), %rdi
    cmpq    %rdi, %rbx
    jl      .vector_done

    # Load 4 column indices (64-bit each)
    vmovdqu (%rcx, %rax, 8), %ymm1
    # Load 4 values
    vmovdqu (%r8, %rax, 8), %ymm3
    # Convert column indices to byte offsets (multiply by 8)
    vpsllq  $3, %ymm1, %ymm1
    # Gather x[col[k]] using mask ymm5 (qword indices, scale 1)
    vgatherqpd (%r9, %ymm1, 1), %ymm5, %ymm2
    # Fused multiply-add: acc += val * x
    vfmadd231pd %ymm2, %ymm3, %ymm0

    addq    $4, %rax
    jmp     .loop_vec

.vector_done:
    # Horizontal reduction of ymm0 to scalar in xmm4
    vextractf128 $1, %ymm0, %xmm5
    vaddpd  %xmm5, %xmm0, %xmm0     # Add high and low 128-bit lanes
    vhaddpd %xmm0, %xmm0, %xmm0     # Pairwise add: [a0+a1, a2+a3]
    vhaddpd %xmm0, %xmm0, %xmm0     # Pairwise add: [sum, sum]
    vmovq   %xmm0, %xmm4            # Move low 64 bits (total sum) to scalar accumulator

    # Scalar cleanup for remaining 1-3 elements
.scalar_loop:
    cmpq    %rax, %rbx
    je      .store_result
    movq    (%rcx, %rax, 8), %rdi       # col[k]
    movsd   (%r8, %rax, 8), %xmm5       # val[k]
    mulsd   (%r9, %rdi, 8), %xmm5       # val * x[col]
    addsd   %xmm5, %xmm4
    incq    %rax
    jmp     .scalar_loop

.zero_row:
    vxorpd  %xmm4, %xmm4, %xmm4

.store_result:
    vmovsd  %xmm4, (%r10, %rsi, 8)      # y[i] = sum

    incq    %rsi
    jmp     .loop_row

.done:
    popq    %rbx
    .cfi_def_cfa_offset 8
    ret
.cfi_endproc
.size spmv, .-spmv
