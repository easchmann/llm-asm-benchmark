    .text
    .globl atax
    .type atax, @function
atax:
    # Arguments:
    # rdi: m
    # rsi: n
    # rdx: A
    # rcx: x
    # r8: y
    # r9: tmp

    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp   # For alignment

    # Save arguments
    movq %rdi, %r12   # m
    movq %rsi, %r13   # n
    movq %rdx, %r14   # A
    movq %rcx, %r15   # x
    movq %r8, %rbx    # y
    movq %r9, %rdi    # tmp

    # Restore original print params if needed by other parts, but we use these regs now.

    # -----------------------------------------------------
    # Phase 1: tmp = A * x
    # for i = 0 to m-1:
    #   sum = 0.0
    #   for j = 0 to n-1:
    #     sum += A[i*n + j] * x[j]
    #   tmp[i] = sum
    # -----------------------------------------------------
    
    xorq %r8, %r8      # i = 0
.loop_rows:
    cmpq %r12, %r8     # i >= m ?
    jge .phase2

    # Compute A row offset: offset = i * n * 8 (since double)
    movq %r8, %rax
    mulq %r13          # rax = i * n
    salq $3, %rax      # rax = i * n * 8
    leaq (%r14, %rax), %rsi   # rsi = pointer to A[i, 0]

    # Setup j loop
    xorq %r9, %r9      # j = 0
    
    # Accumulators
    vxorpd %ymm0, %ymm0, %ymm0  # Sum1
    vxorpd %ymm1, %ymm1, %ymm1  # Sum2
    vxorpd %ymm2, %ymm2, %ymm2  # Sum3
    vxorpd %ymm3, %ymm3, %ymm3  # Sum4

    movq %r13, %rdx
    andq $~31, %rdx   # multiple of 32
    jz .inner_scalar_prep

.inner_vector_32:
    cmpq %rdx, %r9
    jge .inner_vector_rem

    # Load A (32 doubles)
    vmovupd 0(%rsi, %r9, 8), %ymm4
    vmovupd 32(%rsi, %r9, 8), %ymm8
    vmovupd 64(%rsi, %r9, 8), %ymm5
    vmovupd 96(%rsi, %r9, 8), %ymm9
    vmovupd 128(%rsi, %r9, 8), %ymm6
    vmovupd 160(%rsi, %r9, 8), %ymm10
    vmovupd 192(%rsi, %r9, 8), %ymm7
    vmovupd 224(%rsi, %r9, 8), %ymm11

    # Load X
    vmovupd 0(%r15, %r9, 8), %ymm12
    vmovupd 32(%r15, %r9, 8), %ymm13
    vmovupd 64(%r15, %r9, 8), %ymm14
    vmovupd 96(%r15, %r9, 8), %ymm15

    # Multiply and accumulate
    vmulpd %ymm4, %ymm12, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    
    vmulpd %ymm8, %ymm12, %ymm8
    vaddpd %ymm8, %ymm1, %ymm1
    
    vmulpd %ymm5, %ymm13, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2
    
    vmulpd %ymm9, %ymm13, %ymm9
    vaddpd %ymm9, %ymm3, %ymm3

    vmulpd %ymm6, %ymm14, %ymm6
    vaddpd %ymm6, %ymm0, %ymm0
    
    vmulpd %ymm10, %ymm14, %ymm10
    vaddpd %ymm10, %ymm1, %ymm1
    
    vmulpd %ymm7, %ymm15, %ymm7
    vaddpd %ymm7, %ymm2, %ymm2
    
    vmulpd %ymm11, %ymm15, %ymm11
    vaddpd %ymm11, %ymm3, %ymm3

    addq $32, %r9
    jmp .inner_vector_32

.inner_vector_rem:
    movq %r13, %rdx
    andq $~7, %rdx   # multiple of 8
    cmpq %rdx, %r9
    jge .inner_scalar_prep

.inner_vector_8:
    vmovupd 0(%rsi, %r9, 8), %ymm4
    vmovupd 32(%rsi, %r9, 8), %ymm8
    vmovupd 0(%r15, %r9, 8), %ymm12
    
    vmulpd %ymm4, %ymm12, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    
    vmulpd %ymm8, %ymm12, %ymm8
    vaddpd %ymm8, %ymm1, %ymm1
    
    addq $8, %r9
    cmpq %rdx, %r9
    jl .inner_vector_8

.inner_scalar_prep:
    # Horizontal sum the accumulators
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm0, %xmm1, %xmm0

.inner_scalar_loop:
    cmpq %r13, %r9
    jge .store_tmp

    vmovsd 0(%rsi, %r9, 8), %xmm2
    vmovsd 0(%r15, %r9, 8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    
    incq %r9
    jmp .inner_scalar_loop

.store_tmp:
    vmovsd %xmm0, 0(%rdi, %r8, 8)
    incq %r8
    jmp .loop_rows

    # -----------------------------------------------------
    # Phase 2: y = A^T * tmp
    # y_j = sum_{i=0}^{m-1} A[i*n + j] * tmp[i]
    # -----------------------------------------------------
.phase2:
    # Zero out y
    xorq %r8, %r8
    vxorpd %ymm0, %ymm0, %ymm0
.zero_y:
    cmpq %r13, %r8  # r13 is n
    jge .calc_y
    
    movq %r13, %rdx
    subq %r8, %rdx
    cmpq $4, %rdx
    jb .zero_single
    
    vmovupd %ymm0, (%rbx, %r8, 8)
    addq $4, %r8
    jmp .zero_y

.zero_single:
    vmovsd %xmm0, (%rbx, %r8, 8)
    incq %r8
    jmp .zero_y

.calc_y:
    # rdi: tmp (already set)
    # r14: A
    # r15: x (unused now)
    # rbx: y
    # r12: m
    # r13: n
    
    xorq %r8, %r8  # i = 0
.outer_y:
    cmpq %r12, %r8 # i >= m ?
    jge .done

    # Get tmp[i]
    vmovsd 0(%rdi, %r8, 8), %xmm1
    
    # Compute A row offset
    movq %r8, %rax
    mulq %r13
    salq $3, %rax
    leaq (%r14, %rax), %rsi   # rsi = A row i

    xorq %r9, %r9  # j = 0
    
    # Load tmp[i] into all lanes for vectorization
    vbroadcastsd %xmm1, %ymm2

    movq %r13, %rdx
    andq $~7, %rdx
    cmpq %rdx, %r9
    jge .outer_y_remainder

.vector_y:
    # y[j:j+4] = y[j:j+4] + A[i, j:j+4] * tmp[i]
    vmovupd (%rbx, %r9, 8), %ymm3
    vmovupd 0(%rsi, %r9, 8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rbx, %r9, 8)

    vmovupd 32(%rbx, %r9, 8), %ymm3
    vmovupd 32(%rsi, %r9, 8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, 32(%rbx, %r9, 8)

    addq $8, %r9
    cmpq %rdx, %r9
    jl .vector_y

.outer_y_remainder:
    cmpq %r13, %r9
    jge .next_row

.scalar_y:
    vmovsd (%rbx, %r9, 8), %ymm3
    vmovsd 0(%rsi, %r9, 8), %ymm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%rbx, %r9, 8)

    incq %r9
    cmpq %r13, %r9
    jl .scalar_y

.next_row:
    incq %r8
    jmp .outer_y

.done:
    vzeroupper
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
