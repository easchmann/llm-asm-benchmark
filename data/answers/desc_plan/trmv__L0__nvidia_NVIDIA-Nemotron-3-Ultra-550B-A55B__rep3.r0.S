.section .text
.align 16
.globl trmv
.type trmv, @function

trmv:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Register assignment:
    # rdi = n (input)
    # rsi = L (base pointer, will be advanced per row)
    # rdx = x (base pointer)
    # rcx = y (base pointer, will be advanced per row)
    # rbx = stride = n * 8 (bytes between rows of L)
    # r12 = n (copy)
    # r13 = outer loop index i
    # r14 = x base (copy)
    # r9, r10 = temporary pointers for inner loop
    # r8  = remainder count
    # rax = vector loop count

    movq    %rdi, %r12           # r12 = n
    movq    %rdi, %rbx
    salq    $3, %rbx             # rbx = n * 8 (stride in bytes)
    movq    %rdx, %r14           # r14 = x base
    xorq    %r13, %r13           # r13 = i = 0

    # rsi already holds L base (L_row for i=0)
    # rcx already holds y base (y_ptr for i=0)

outer_loop:
    # Zero vector accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

    # Set up pointers for this row
    movq    %rsi, %r9            # r9 = L_row
    movq    %r14, %r10           # r10 = x_base

    # Compute vector count and remainder for this row (len = i+1)
    movq    %r13, %rax           # rax = i
    incq    %rax                 # rax = i+1 = len
    movq    %rax, %r8            # r8 = len
    shrq    $2, %rax             # rax = vec_count = len / 4
    andq    $3, %r8              # r8 = rem = len % 4

    # Vector loop (process 4 doubles per iteration)
    testq   %rax, %rax
    jz      after_vector

vector_loop:
    vmovupd (%r9), %ymm1         # load 4 doubles from L
    vmovupd (%r10), %ymm2        # load 4 doubles from x
    vmulpd  %ymm2, %ymm1, %ymm1  # multiply
    vaddpd  %ymm1, %ymm0, %ymm0  # accumulate
    addq    $32, %r9             # advance L pointer by 4*8
    addq    $32, %r10            # advance x pointer by 4*8
    decq    %rax
    jnz     vector_loop

after_vector:
    # Horizontal sum of ymm0 (4 doubles) -> xmm0 (low 64 bits)
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits -> xmm1
    vaddpd       %xmm1, %xmm0, %xmm0 # add high to low
    vhaddpd      %xmm0, %xmm0, %xmm0 # horizontal add -> sum in low 64 bits

    # Scalar tail for remainder elements (0..3)
    testq   %r8, %r8
    jz      store_result

scalar_loop:
    vmovsd  (%r9), %xmm1         # load one double from L
    vmovsd  (%r10), %xmm2        # load one double from x
    vmulsd  %xmm2, %xmm1, %xmm1  # multiply
    vaddsd  %xmm1, %xmm0, %xmm0  # accumulate into xmm0 (low element)
    addq    $8, %r9
    addq    $8, %r10
    decq    %r8
    jnz     scalar_loop

store_result:
    vmovsd  %xmm0, (%rcx)        # store y[i]

    # Advance to next row
    addq    %rbx, %rsi           # L_row += stride
    addq    $8, %rcx             # y_ptr += 8
    incq    %r13                 # i++
    cmpq    %r12, %r13
    jl      outer_loop

    # Epilogue: restore callee-saved registers and return
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmv, .-trmv
