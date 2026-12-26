.globl syrk
.section .text

syrk:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    # Allocate local space (aligned to 16 bytes)
    subq $24, %rsp

    # Store alpha and beta on stack
    movsd %xmm0, -8(%rsp)
    movsd %xmm1, -16(%rsp)

    # Save parameters
    movq %rdi, %rbx          # n
    movq %rsi, %rbp          # m
    movq %rdx, %r13          # C
    movq %rcx, %r12          # A

    # i = 0
    xorq %r14, %r14

outer_loop:
    cmpq %rbx, %r14
    jge outer_loop_end

    # row_i_ptr = A + i*m
    movq %r12, %r8
    movq %r14, %rax
    imulq %rbp, %rax
    addq %rax, %r8
    movq %r8, %r9            # keep row_i_ptr in r9

    # j = 0
    xorq %r15, %r15

inner_loop:
    cmpq %r14, %r15
    jg inner_loop_end

    # row_j_ptr = A + j*m
    movq %r12, %r10
    movq %r15, %rax
    imulq %rbp, %rax
    addq %rax, %r10

    # Compute dot product:
    #   sum_{k=0}^{m-1} row_i[k] * row_j[k]
    vxorpd %ymm0, %ymm0, %ymm0   # accumulator = 0
    xorq %r11, %r11               # k = 0

    # Vector loop (4 doubles at a time) if m >= 4
    cmpq $4, %rbp
    jl scalar_tail
vector_loop:
    leaq 4(%r11), %rax
    cmpq %rbp, %rax
    jg scalar_tail
    vmovupd (%r9,%r11,8), %ymm1
    vmovupd (%r10,%r11,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq $4, %r11
    jmp vector_loop

scalar_tail:
    # Handle remaining scalar elements
    cmpq %rbp, %r11
    jge dot_done
scalar_loop:
    movsd (%r9,%r11,8), %xmm1
    movsd (%r10,%r11,8), %xmm2
    mulsd %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %r11
    cmpq %rbp, %r11
    jl scalar_loop

dot_done:
    # Reduce ymm0 to a single double in xmm0
    vperm2f128 $0x01, %ymm0, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vmovhlps %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    # Update C[i*n + j]
    movq %r14, %rax
    imulq %rbx, %rax          # i*n
    addq %r15, %rax           # i*n + j
    imulq $8, %rax            # byte offset
    leaq (%r13,%rax), %rdx    # pointer to C[i][j]

    movsd (%rdx), %xmm1       # original C value
    movsd -16(%rsp), %xmm2    # beta
    mulsd %xmm1, %xmm2        # beta * C[i][j]

    movsd -8(%rsp), %xmm3     # alpha
    mulsd %xmm0, %xmm3        # alpha * dot

    addsd %xmm2, %xmm3        # result
    movsd %xmm3, (%rdx)       # store back

    incq %r15
    jmp inner_loop

inner_loop_end:
    incq %r14
    jmp outer_loop

outer_loop_end:
    # Restore stack and callee-saved registers
    addq $24, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
