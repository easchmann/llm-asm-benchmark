.text
.globl atax

atax:
    # Save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Load arguments into callee-saved registers
    mov %rdi, %r12    # m
    mov %rsi, %r13    # n
    mov %rdx, %r14    # A
    mov %rcx, %r15    # x
    mov %r8,  %rbx    # y
    mov %r9,  %rbp    # tmp

    # Precompute n - 3 for vector loop bounds
    mov %r13, %r10
    sub $3, %r10

    # Part 1: Compute tmp = A * x
    # tmp[i] = dot(A[i], x) for i in 0..m-1
    xor %rax, %rax    # i = 0
part1_loop:
    cmp %r12, %rax
    jge part1_done

    # Compute base address of row i: A + i * n
    mov %rax, %r11
    imul %r13, %r11
    lea (%r14, %r11, 8), %r11   # %r11 = A + i*n*8 (byte offset)

    # Initialize accumulators
    vxorpd ymm0, ymm0, ymm0     # vector accumulator
    vxorpd xmm3, xmm3, xmm3     # scalar remainder accumulator

    xor %rdx, %rdx              # j = 0 (in doubles)

    # Vector loop for the dot product
    cmp $4, %r13
    jb part1_scalar
    cmp %r10, %rdx
    jae part1_scalar

part1_vec_loop:
    # Load A[i][j..j+3] and x[j..j+3]
    lea (%r11, %rdx, 8), %r10
    lea (%r15, %rdx, 8), %r11
    vmovupd ymm1, (%r10)
    vmovupd ymm2, (%r11)
    vmulpd ymm1, ymm1, ymm2
    vaddpd ymm0, ymm0, ymm1
    add $4, %rdx
    cmp %r10, %rdx
    jl part1_vec_loop

part1_scalar:
    # Scalar remainder
    cmp %r13, %rdx
    jge part1_horiz

part1_scalar_loop:
    lea (%r11, %rdx, 8), %r10
    lea (%r15, %rdx, 8), %r11
    movsd xmm1, (%r10)
    movsd xmm2, (%r11)
    vmulpd xmm1, xmm1, xmm2
    addsd xmm3, xmm3, xmm1
    add $1, %rdx
    cmp %r13, %rdx
    jl part1_scalar_loop

part1_horiz:
    # Horizontal sum of ymm0
    # Lower 128 bits
    vmovlpd xmm4, ymm0
    # Upper 128 bits
    vextracthpd xmm5, ymm0, 1
    # Add
    vaddpd xmm4, xmm4, xmm5
    # Now xmm4 = [a0+a2, a1+a3]
    # Swap lanes
    vshufpd xmm5, xmm4, xmm4, 1
    vaddpd xmm4, xmm4, xmm5
    # xmm4 = [sum, sum]
    # Add to scalar accumulator
    addsd xmm3, xmm3, xmm4

    # Store tmp[i]
    movsd xmm3, (%rbp, %rax, 8)

    inc %rax
    jmp part1_loop
part1_done:

    # Part 2: Compute y = A^T * tmp
    # First, zero out y
    xor %rdx, %rdx    # j = 0
    cmp $4, %r13
    jb part2_scalar_zero
    cmp %r10, %rdx
    jae part2_scalar_zero

part2_vec_zero:
    vxorpd ymm0, ymm0, ymm0
    lea (%rbx, %rdx, 8), %r11
    vmovupd ymm0, (%r11)
    add $4, %rdx
    cmp %r10, %rdx
    jl part2_vec_zero

part2_scalar_zero:
    cmp %r13, %rdx
    jge part2_accumulate

part2_scalar_zero_loop:
    vxorpd xmm0, xmm0, xmm0
    lea (%rbx, %rdx, 8), %r11
    movsd xmm0, (%r11)
    add $1, %rdx
    cmp %r13, %rdx
    jl part2_scalar_zero_loop

part2_accumulate:
    # Accumulate y += A^T * tmp
    xor %rax, %rax    # i = 0

part2_loop:
    cmp %r12, %rax
    jge part2_done

    # Load t = tmp[i]
    movsd xmm0, (%rbp, %rax, 8)

    # Compute base address of row i
    mov %rax, %r11
    imul %r13, %r11
    lea (%r14, %r11, 8), %r11   # %r11 = A + i*n*8

    xor %rdx, %rdx    # j = 0

    # Vector loop
    cmp $4, %r13
    jb part2_scalar
    cmp %r10, %rdx
    jae part2_scalar

part2_vec_loop:
    # Broadcast tmp[i] to 256-bit
    vpbroadcastq ymm1, qword ptr (%rbp, %rax, 8)
    # Load A[i][j..j+3]
    lea (%r11, %rdx, 8), %r10
    vmovupd ymm2, (%r10)
    # Multiply
    vmulpd ymm2, ymm2, ymm1
    # Load y[j..j+3]
    lea (%rbx, %rdx, 8), %r10
    vmovupd ymm3, (%r10)
    # Add
    vaddpd ymm3, ymm3, ymm2
    # Store back
    vmovupd ymm3, (%r10)
    add $4, %rdx
    cmp %r10, %rdx
    jl part2_vec_loop

part2_scalar:
    cmp %r13, %rdx
    jge part2_next_i

part2_scalar_loop:
    # Load A[i][j]
    lea (%r11, %rdx, 8), %r10
    movsd xmm1, (%r10)
    # Multiply by t
    vmulpd xmm1, xmm1, xmm0
    # Load y[j]
    lea (%rbx, %rdx, 8), %r10
    movsd xmm2, (%r10)
    # Add
    vaddpd xmm2, xmm2, xmm1
    # Store
    movsd xmm2, (%r10)
    add $1, %rdx
    cmp %r13, %rdx
    jl part2_scalar_loop

part2_next_i:
    inc %rax
    jmp part2_loop
part2_done:

    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
