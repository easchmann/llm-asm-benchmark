.text
.global trmv
.type trmv, @function

trmv:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Argument copies
    movq    %rdi, %rbx        # n
    movq    %rsi, %r12        # L
    movq    %rdx, %r13        # x
    movq    %rcx, %r14        # y

    # Initialize outer loop
    xorq    %r8, %r8          # i = 0
    movq    %r12, %r9         # row_start = L

outer_loop:
    cmpq    %r8, %rbx
    jge     done              # if i >= n, exit

    # Set up pointers for current row
    movq    %r13, %r11        # x_ptr = x
    movq    %r9, %rax         # L_ptr = row_start

    # Clear accumulators
    vxorpd  %ymm0, %ymm0, %ymm0   # vector accumulator
    vxorpd  %xmm3, %xmm3, %xmm3   # scalar remainder accumulator

    # Compute number of elements in this row: i+1
    leaq    1(%r8), %r10      # r10 = i+1
    shrq    $2, %r10          # vec_count = (i+1) / 4
    jz      remainder_setup   # if vec_count == 0, skip vector loop

vector_loop:
    vmovupd (%rax), %ymm1     # load 4 doubles from L
    vmovupd (%r11), %ymm2     # load 4 doubles from x
    vmulpd  %ymm2, %ymm1, %ymm1   # multiply
    vaddpd  %ymm1, %ymm0, %ymm0   # accumulate
    addq    $32, %rax         # advance L pointer by 4*8
    addq    $32, %r11         # advance x pointer by 4*8
    decq    %r10
    jnz     vector_loop

remainder_setup:
    # rem = (i+1) & 3
    leaq    1(%r8), %r10
    andq    $3, %r10
    jz      reduce            # if rem == 0, skip remainder loop

remainder_loop:
    movsd   (%rax), %xmm4     # load one double from L
    mulsd   (%r11), %xmm4     # multiply by x
    vaddsd  %xmm4, %xmm3, %xmm3   # accumulate in scalar register
    addq    $8, %rax
    addq    $8, %r11
    decq    %r10
    jnz     remainder_loop

reduce:
    # Horizontal reduction of ymm0 (4 doubles) to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm4   # high 128 bits
    vaddpd  %xmm4, %xmm0, %xmm0     # add high to low
    vhaddpd %xmm0, %xmm0, %xmm0     # pairwise add -> sum in both lanes
    # sum is now in low 64 bits of xmm0 (and high 64 bits)

    # Add scalar remainder
    vaddsd  %xmm3, %xmm0, %xmm0

    # Store result y[i] = sum
    movsd   %xmm0, (%r14,%r8,8)

    # Next row
    incq    %r8                 # i++
    leaq    (%r9,%rbx,8), %r9   # row_start += n*8
    jmp     outer_loop

done:
    vzeroupper                  # clean upper YMM state for ABI

    # Epilogue: restore callee-saved registers
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmv, .-trmv
