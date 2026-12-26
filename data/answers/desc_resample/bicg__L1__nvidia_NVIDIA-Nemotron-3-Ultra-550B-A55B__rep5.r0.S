.section .text
.globl bicg
.type bicg, @function
bicg:
    # Load 7th argument (r) from stack before pushing callee-saved registers
    movq 8(%rsp), %r10            # r base address

    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved registers
    movq %rdi, %rbx               # m
    movq %rsi, %rbp               # n
    movq %rdx, %r12               # A
    movq %rcx, %r13               # s
    movq %r8, %r14                # q
    movq %r9, %r15                # p
    # r10 already holds r

    # Zero s array (length m)
    vxorps %ymm0, %ymm0, %ymm0
    movq %rbx, %rcx               # m
    shrq $2, %rcx                 # chunk count
    xorq %rax, %rax               # index
    testq %rcx, %rcx
    jz .zero_rem
.zero_loop:
    vmovupd %ymm0, (%r13,%rax,8)
    addq $4, %rax
    decq %rcx
    jnz .zero_loop
.zero_rem:
    movq %rbx, %rcx
    andq $3, %rcx                 # remainder
    testq %rcx, %rcx
    jz .zero_done
.zero_scalar:
    vmovsd %xmm0, (%r13,%rax,8)
    incq %rax
    decq %rcx
    jnz .zero_scalar
.zero_done:

    # Set up outer loop pointers and constants
    movq %r12, %rdx               # row_ptr = A
    movq %r10, %r9                # r_ptr = r
    movq %r14, %rsi               # q_ptr = q
    movq %rbx, %r8
    shlq $3, %r8                  # row_stride = m * 8
    movq %rbx, %r11
    shrq $2, %r11                 # chunk_count = m / 4 (constant)

    testq %rbp, %rbp
    jz .done
.outer_loop:
    # Initialize accumulators
    vxorps %ymm1, %ymm1, %ymm1    # vector dot accumulator
    vxorps %xmm6, %xmm6, %xmm6    # scalar remainder dot accumulator

    # Load r[i] and broadcast to ymm2
    vmovsd (%r9), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Inner vector loop over chunks
    movq %r11, %rax               # loop counter = chunk_count
    xorq %rcx, %rcx               # element index j = 0
    testq %rax, %rax
    jz .inner_rem
.inner_vec_loop:
    vmovupd (%rdx,%rcx,8), %ymm3      # load A[i][j..j+3]
    vmovupd (%r15,%rcx,8), %ymm4      # load p[j..j+3]
    vmulpd %ymm3, %ymm4, %ymm0
    vaddpd %ymm0, %ymm1, %ymm1        # dot += A * p
    vmovupd (%r13,%rcx,8), %ymm5      # load s[j..j+3]
    vmulpd %ymm2, %ymm3, %ymm0
    vaddpd %ymm0, %ymm5, %ymm5        # s += r[i] * A
    vmovupd %ymm5, (%r13,%rcx,8)      # store s[j..j+3]
    addq $4, %rcx
    decq %rax
    jnz .inner_vec_loop

.inner_rem:
    # Handle remainder elements (m % 4)
    movq %rbx, %rax
    subq %rcx, %rax               # rax = remainder count
    testq %rax, %rax
    jz .hsum
.rem_loop:
    vmovsd (%rdx,%rcx,8), %xmm3       # A[i][j]
    vmovsd (%r15,%rcx,8), %xmm4       # p[j]
    vmulsd %xmm3, %xmm4, %xmm7        # prod = A * p
    vaddsd %xmm7, %xmm6, %xmm6        # accumulate remainder dot

    # s update
    vmovsd (%r13,%rcx,8), %xmm5
    vmulsd %xmm2, %xmm3, %xmm0
    vaddsd %xmm0, %xmm5, %xmm5        # s += r[i] * A
    vmovsd %xmm5, (%r13,%rcx,8)

    incq %rcx
    decq %rax
    jnz .rem_loop

.hsum:
    # Horizontal sum of ymm1 (4 partial sums)
    vextractf128 $1, %ymm1, %xmm3
    vaddpd %xmm3, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    # Add remainder dot
    vaddsd %xmm6, %xmm1, %xmm1
    # Store q[i]
    vmovsd %xmm1, (%rsi)

    # Advance pointers for next row
    addq %r8, %rdx            # row_ptr += row_stride
    addq $8, %r9              # r_ptr += 8
    addq $8, %rsi             # q_ptr += 8
    decq %rbp
    jnz .outer_loop

.done:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size bicg, .-bicg
