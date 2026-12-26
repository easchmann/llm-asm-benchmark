    .text
    .globl spmv

spmv:
    # Arguments (System V AMD64):
    #   rdi = nrows
    #   rsi = ncols
    #   rdx = rowptr
    #   rcx = col
    #   r8  = val
    #   r9  = x
    #   [rsp+16] = y

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # After 5 pushes, original [rsp+16] is now at [rsp + 5*8 + 16] = [rsp + 56]
    movq    56(%rsp), %rbx        # rbx = y

    movq    %rdi, %rax            # rax = nrows
    movq    %rdx, %r12            # r12 = rowptr
    movq    %rcx, %r13            # r13 = col
    movq    %r8,  %r14            # r14 = val
    movq    %r9,  %r15            # r15 = x

    # Outer loop: i = 0 to nrows-1
    xorl    %r11d, %r11d          # r11 = i = 0

.Louter:
    cmpq    %rax, %r11
    jge     .Louter_done

    # Load rowptr[i] and rowptr[i+1]
    movq    (%r12, %r11, 8), %r10 # r10 = rowptr[i] = k_start
    movq    8(%r12, %r11, 8), %r8 # r8  = rowptr[i+1] = k_end

    # Initialize accumulator
    xorps   %xmm0, %xmm0

    # Inner loop: if k_start < k_end
    cmpq    %r8, %r10
    jge     .Linner_done

.Linner:
    # r10 = k
    # Load col[k]
    movq    (%r13, %r10, 8), %rax # rax = col[k]

    # Load x[col[k]]
    movsd   (%r15, %rax, 8), %xmm1  # xmm1 = x[col[k]]

    # Load val[k]
    movsd   (%r14, %r10, 8), %xmm2  # xmm2 = val[k]

    # Multiply
    mulsd   %xmm1, %xmm2            # xmm2 = val[k] * x[col[k]]

    # Accumulate
    addsd   %xmm2, %xmm0

    # Increment k
    incq    %r10

    # Check if k < k_end
    cmpq    %r8, %r10
    jl      .Linner

.Linner_done:
    # Store y[i] = xmm0
    movsd   %xmm0, (%rbx, %r11, 8)

    # Increment i
    incq    %r11
    jmp     .Louter

.Louter_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
