.section .text
.globl bicg
.type bicg, @function
bicg:
    # Load 7th argument (r) from stack (8(%rsp) at entry)
    movq 8(%rsp), %r10

    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13

    # r13 = s base (4th argument in %rcx)
    movq %rcx, %r13

    # r12 = vector_limit = m & -4 (m in %rdi)
    movq %rdi, %r12
    andq $-4, %r12

    # Zero s array (length m)
    vxorpd %ymm0, %ymm0, %ymm0
    movq %r13, %rax
    xorq %rbx, %rbx
    testq %r12, %r12
    jz 1f
2:
    vmovupd %ymm0, (%rax,%rbx,8)
    addq $4, %rbx
    cmpq %r12, %rbx
    jl 2b
1:
    cmpq %rdi, %rbx
    je 3f
    vmovq %xmm0, (%rax,%rbx,8)
    incq %rbx
    jmp 1b
3:

    # Outer loop over rows i = 0 .. n-1 (n in %rsi)
    xorq %r11, %r11           # i = 0
    testq %rsi, %rsi
    jz .Lend_outer            # n >= 1 per problem, but safe

.Louter_loop:
    # Load r_i and broadcast to ymm1
    vmovsd (%r10,%r11,8), %xmm7
    vbroadcastsd %xmm7, %ymm1

    # Zero ymm0 for q_i vector accumulation
    vxorpd %ymm0, %ymm0, %ymm0

    # Compute A_row_ptr = A_base + i*m*8
    movq %rdx, %rax
    movq %r11, %rcx
    imulq %rdi, %rcx
    leaq (%rax,%rcx,8), %rax

    # Inner vector loop (process 4 columns at a time)
    xorq %rbx, %rbx
    testq %r12, %r12
    jz .Lafter_vector

.Lvector_loop:
    vmovupd (%rax,%rbx,8), %ymm2          # A[i*m + j .. j+3]
    vmovupd (%r9,%rbx,8), %ymm3           # p[j .. j+3]
    vmulpd %ymm2, %ymm3, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0            # accumulate q_i partial sums

    vmulpd %ymm2, %ymm1, %ymm5            # A_row * r_i
    vmovupd (%r13,%rbx,8), %ymm6          # s[j .. j+3]
    vaddpd %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r13,%rbx,8)          # store updated s

    addq $4, %rbx
    cmpq %r12, %rbx
    jl .Lvector_loop

.Lafter_vector:
    # Horizontal sum of ymm0 -> xmm0 (q_i from vector part)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vmovhlps %xmm0, %xmm0, %xmm1          # Fixed: 3-operand VEX form
    vaddsd %xmm1, %xmm0, %xmm0

    # Scalar loop for remaining columns
.Lscalar_loop:
    cmpq %rdi, %rbx
    jge .Linner_done

    vmovsd (%rax,%rbx,8), %xmm2           # A[i*m + j]
    vmovsd (%r9,%rbx,8), %xmm3            # p[j]
    vmulsd %xmm2, %xmm3, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0            # accumulate q_i

    vmovsd (%r13,%rbx,8), %xmm5           # s[j]
    vmulsd %xmm2, %xmm7, %xmm6            # A[i*m+j] * r_i
    vaddsd %xmm6, %xmm5, %xmm5
    vmovsd %xmm5, (%r13,%rbx,8)           # store updated s

    incq %rbx
    jmp .Lscalar_loop

.Linner_done:
    # Store q_i
    vmovsd %xmm0, (%r8,%r11,8)

    incq %r11
    cmpq %rsi, %r11
    jl .Louter_loop

.Lend_outer:
    # Restore callee-saved registers
    popq %r13
    popq %r12
    popq %rbx
    ret
