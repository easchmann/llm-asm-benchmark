    .text
    .globl heat3d
    .type heat3d, @function

    .section .rodata
    .align 32
point125:
    .double 0.125, 0.125, 0.125, 0.125

heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    vzeroupper

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Compute r15 = 8*n*n (plane stride)
    movq %rsi, %rax
    imulq %rsi, %rax                # n*n
    shlq $3, %rax                   # 8*n*n
    movq %rax, %r15

    # rdi = 2*tsteps (number of half-steps)
    leaq (%rdi,%rdi), %rdi

    vbroadcastsd point125(%rip), %ymm15

    # Register usage:
    # rdi: remaining half-steps
    # rsi: n
    # rdx: source array
    # rcx: dest array
    # r8: i
    # r9: j
    # r10: k
    # r11: vector loop end
    # r12: j-1 line pointer
    # r13: source line pointer
    # r14: dest line pointer
    # r15: 8*n*n

.Lhalf_step_loop:
    # i from 1 to n-2
    movq $1, %r8
.Li_loop:
    leaq -2(%rsi), %rax
    cmpq %rax, %r8
    jg .Ldone_i

    # j from 1 to n-2
    movq $1, %r9
.Lj_loop:
    leaq -2(%rsi), %rax
    cmpq %rax, %r9
    jg .Ldone_j

    # Compute base offset for (i,j,0)
    movq %r8, %rax
    imulq %rsi, %rax                # i*n
    addq %r9, %rax                  # i*n + j
    imulq %rsi, %rax                # (i*n+j)*n
    shlq $3, %rax                   # byte offset

    # Set up source and dest pointers
    leaq (%rdx,%rax), %r13          # r13 = source + offset
    leaq (%rcx,%rax), %r14          # r14 = dest + offset

    # i-1 and i+1 lines
    movq %r13, %rbx
    subq %r15, %rbx                 # rbx = source - 8*n*n (i-1)
    movq %r13, %rbp
    addq %r15, %rbp                 # rbp = source + 8*n*n (i+1)

    # Compute 8*n for j-1/j+1 offsets
    movq %rsi, %rax
    shlq $3, %rax                   # rax = 8*n

    # j-1 and j+1 lines
    movq %r13, %r12
    subq %rax, %r12                 # r12 = source - 8*n (j-1)
    movq %r13, %r11
    addq %rax, %r11                 # r11 = source + 8*n (j+1)

    # Vector loop over k: k from 1 to vector_end-1
    # vector_end = 1 + ((n-2) & -4)
    movq %rsi, %rax
    subq $2, %rax
    andq $-4, %rax
    addq $1, %rax
    movq %rax, %r11                 # r11 = vector loop end

    movq $1, %r10                   # k
.Lk_vector:
    cmpq %r11, %r10
    jge .Lk_scalar_setup

    # Load 4 doubles at k
    vmovupd (%r13,%r10,8), %ymm0     # center c
    vmovupd (%rbp,%r10,8), %ymm1     # A[i+1][j][k]
    vmovupd (%rbx,%r10,8), %ymm2     # A[i-1][j][k]
    vmovupd (%r12,%r10,8), %ymm3     # A[i][j-1][k]
    vmovupd (%r11,%r10,8), %ymm4     # A[i][j+1][k]
    vmovupd 8(%r13,%r10,8), %ymm5    # A[i][j][k+1]
    vmovupd -8(%r13,%r10,8), %ymm6   # A[i][j][k-1]

    # d_i = A[i+1] - 2*c + A[i-1]
    vaddpd %ymm2, %ymm1, %ymm7
    vaddpd %ymm0, %ymm0, %ymm8
    vsubpd %ymm8, %ymm7, %ymm7       # d_i

    # d_j = A[i][j+1] - 2*c + A[i][j-1]
    vaddpd %ymm3, %ymm4, %ymm8
    vaddpd %ymm0, %ymm0, %ymm9
    vsubpd %ymm9, %ymm8, %ymm8       # d_j

    # d_k = A[i][j][k+1] - 2*c + A[i][j][k-1]
    vaddpd %ymm6, %ymm5, %ymm9
    vaddpd %ymm0, %ymm0, %ymm10
    vsubpd %ymm10, %ymm9, %ymm9      # d_k

    # result = c + 0.125*(d_i + d_j + d_k)
    vaddpd %ymm8, %ymm7, %ymm7
    vaddpd %ymm9, %ymm7, %ymm7
    vmulpd %ymm15, %ymm7, %ymm7
    vaddpd %ymm0, %ymm7, %ymm7

    vmovupd %ymm7, (%r14,%r10,8)

    addq $4, %r10
    jmp .Lk_vector

.Lk_scalar_setup:
    # Scalar loop for remaining k values
.Lk_scalar:
    leaq -1(%rsi), %rax
    cmpq %rax, %r10
    jge .Ldone_k

    # Load scalars
    movsd (%r13,%r10,8), %xmm0       # c
    movsd (%rbp,%r10,8), %xmm1       # A[i+1][j][k]
    movsd (%rbx,%r10,8), %xmm2       # A[i-1][j][k]
    movsd (%r12,%r10,8), %xmm3       # A[i][j-1][k]
    movsd (%r11,%r10,8), %xmm4       # A[i][j+1][k]
    movsd 8(%r13,%r10,8), %xmm5      # A[i][j][k+1]
    movsd -8(%r13,%r10,8), %xmm6     # A[i][j][k-1]

    # d_i = A[i+1] - 2*c + A[i-1]
    movsd %xmm1, %xmm7
    addsd %xmm2, %xmm7
    movsd %xmm0, %xmm8
    addsd %xmm0, %xmm8
    subsd %xmm8, %xmm7               # d_i

    # d_j = A[i][j+1] - 2*c + A[i][j-1]
    movsd %xmm4, %xmm8
    addsd %xmm3, %xmm8
    movsd %xmm0, %xmm9
    addsd %xmm0, %xmm9
    subsd %xmm9, %xmm8               # d_j

    # d_k = A[i][j][k+1] - 2*c + A[i][j][k-1]
    movsd %xmm5, %xmm9
    addsd %xmm6, %xmm9
    movsd %xmm0, %xmm10
    addsd %xmm0, %xmm10
    subsd %xmm10, %xmm9              # d_k

    # result = c + 0.125*(d_i + d_j + d_k)
    addsd %xmm8, %xmm7
    addsd %xmm9, %xmm7
    mulsd %xmm15, %xmm7
    addsd %xmm0, %xmm7

    movsd %xmm7, (%r14,%r10,8)

    incq %r10
    jmp .Lk_scalar

.Ldone_k:
    incq %r9
    jmp .Lj_loop

.Ldone_j:
    incq %r8
    jmp .Li_loop

.Ldone_i:
    # Swap source and dest for next half-step
    xchgq %rdx, %rcx
    decq %rdi
    jnz .Lhalf_step_loop

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    vzeroupper
    ret
    .size heat3d, .-heat3d
