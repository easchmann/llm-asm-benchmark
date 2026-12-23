.section .text
.global syrk
.type syrk, @function

syrk:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved registers
    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # m
    movq    %rdx, %r14          # C
    movq    %rcx, %r15          # A

    # Precompute strides (bytes per row)
    movq    %r13, %r10          # m
    shlq    $3, %r10            # stride_A = m * 8
    movq    %r12, %r11          # n
    shlq    $3, %r11            # stride_C = n * 8

    # Compute vector loop count (m/4) and remainder (m%4)
    movq    %r13, %rsi          # m
    xorq    %rdx, %rdx
    movq    $4, %rdi
    divq    %rdi                # RAX = m/4, RDX = m%4
    movq    %rax, %rsi          # vec_count
    movq    %rdx, %rdi          # remainder

    # Initialize row pointers for outer loop
    movq    %r15, %r8           # row_A_i = A
    movq    %r14, %r9           # row_C_i = C

    # Outer loop: i = 0 .. n-1
    xorq    %rbx, %rbx          # i = 0

.outer_loop:
    # Inner loop: j = 0 .. i
    xorq    %rbp, %rbp          # j = 0
    movq    %r15, %rax          # row_A_j = A

.inner_loop:
    # Compute dot product of row_A_i (R8) and row_A_j (RAX)
    vxorpd  %ymm2, %ymm2, %ymm2     # zero vector accumulator

    # Vector loop (4 doubles per iteration)
    movq    %rsi, %rcx              # vec_count
    testq   %rcx, %rcx
    jz      .vector_loop_done
    xorq    %rdx, %rdx              # byte offset = 0

.vector_loop:
    vmovupd (%r8,%rdx), %ymm3       # load 4 doubles from A[i]
    vmovupd (%rax,%rdx), %ymm4      # load 4 doubles from A[j]
    vmulpd  %ymm4, %ymm3, %ymm3     # multiply
    vaddpd  %ymm3, %ymm2, %ymm2     # accumulate
    addq    $32, %rdx               # next 4 doubles (32 bytes)
    decq    %rcx
    jnz     .vector_loop

.vector_loop_done:
    # Horizontal sum of YMM2 -> XMM2 (low 64 bits)
    vextractf128 $1, %ymm2, %xmm3   # high 128 bits to XMM3
    vaddpd       %xmm3, %xmm2, %xmm2# add high to low
    vhaddpd      %xmm2, %xmm2, %xmm2# horizontal add adjacent pairs -> total sum in low 64 bits

    # Remainder loop (scalar)
    movq    %rdi, %rcx              # remainder
    testq   %rcx, %rcx
    jz      .remainder_loop_done
    # RDX already at vec_count*32 (or 0 if vec_count=0)
    vxorpd  %xmm5, %xmm5, %xmm5     # zero scalar accumulator

.remainder_loop:
    movsd   (%r8,%rdx), %xmm3
    mulsd   (%rax,%rdx), %xmm3
    addsd   %xmm3, %xmm5
    addq    $8, %rdx
    decq    %rcx
    jnz     .remainder_loop

.remainder_loop_done:
    addsd   %xmm5, %xmm2            # total dot product in XMM2 (low 64 bits)

    # Update C[i][j] = beta * C[i][j] + alpha * dot
    mulsd   %xmm0, %xmm2            # alpha * dot
    movsd   (%r9,%rbp,8), %xmm3     # load C[i][j]
    mulsd   %xmm1, %xmm3            # beta * C[i][j]
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r9,%rbp,8)     # store

    # Next j
    incq    %rbp
    addq    %r10, %rax              # row_A_j += stride_A
    cmpq    %rbx, %rbp
    jle     .inner_loop

    # Next i
    incq    %rbx
    addq    %r10, %r8               # row_A_i += stride_A
    addq    %r11, %r9               # row_C_i += stride_C
    cmpq    %r12, %rbx
    jl      .outer_loop

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size syrk, .-syrk
