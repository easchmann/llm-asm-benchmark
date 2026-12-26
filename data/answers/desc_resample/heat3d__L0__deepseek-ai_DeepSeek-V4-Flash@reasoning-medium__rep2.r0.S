.globl heat3d
.text
heat3d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rdi, %r12      # tsteps
    movq %rsi, %r13      # n
    movq %rdx, %r14      # A
    movq %rcx, %r15      # B

    # n^2
    movq %r13, %rax
    imulq %r13, %rax
    movq %rax, %rbx

    # t loop
.Lt_loop:
    cmpq $0, %r12
    je .Ldone

    # Pass 1: B = f(A)
    movq %r13, %rcx
    subq $1, %rcx        # rcx = n-1 (loop limit)

    movq $1, %r8         # i = 1
.L1_i:
    cmpq %rcx, %r8
    jge .L1_end_i

    # base_i = i * n^2
    movq %r8, %rax
    imulq %rbx, %rax
    movq %rax, %r11

    movq $1, %r9         # j = 1
.L1_j:
    cmpq %rcx, %r9
    jge .L1_end_j

    # base_ij = base_i + j*n
    movq %r11, %rax
    movq %r9, %rdx
    imulq %r13, %rdx
    addq %rdx, %rax

    movq $1, %r10        # k = 1
.L1_k:
    cmpq %rcx, %r10
    jge .L1_end_k

    # offset = base_ij + k
    movq %rax, %rdx
    addq %r10, %rdx

    # load A[off]
    movsd (%r14,%rdx,8), %xmm0

    # sum = 0
    xorpd %xmm1, %xmm1

    # add A[off+n^2]
    movq %rdx, %rsi
    addq %rbx, %rsi
    movsd (%r14,%rsi,8), %xmm2
    addsd %xmm2, %xmm1

    # add A[off-n^2]
    movq %rdx, %rsi
    subq %rbx, %rsi
    movsd (%r14,%rsi,8), %xmm2
    addsd %xmm2, %xmm1

    # add A[off+n]
    movq %rdx, %rsi
    addq %r13, %rsi
    movsd (%r14,%rsi,8), %xmm2
    addsd %xmm2, %xmm1

    # add A[off-n]
    movq %rdx, %rsi
    subq %r13, %rsi
    movsd (%r14,%rsi,8), %xmm2
    addsd %xmm2, %xmm1

    # add A[off+1]
    movq %rdx, %rsi
    incq %rsi
    movsd (%r14,%rsi,8), %xmm2
    addsd %xmm2, %xmm1

    # add A[off-1]
    movq %rdx, %rsi
    decq %rsi
    movsd (%r14,%rsi,8), %xmm2
    addsd %xmm2, %xmm1

    # sum += 2*A[off]
    addsd %xmm0, %xmm1
    addsd %xmm0, %xmm1

    # multiply by 0.125
    mulsd .LC0_125(%rip), %xmm1

    # store to B[off]
    movsd %xmm1, (%r15,%rdx,8)

    incq %r10
    jmp .L1_k
.L1_end_k:
    incq %r9
    jmp .L1_j
.L1_end_j:
    incq %r8
    jmp .L1_i
.L1_end_i:

    # Pass 2: A = f(B)
    # rcx already holds n-1
    movq $1, %r8         # i = 1
.L2_i:
    cmpq %rcx, %r8
    jge .L2_end_i

    # base_i = i * n^2
    movq %r8, %rax
    imulq %rbx, %rax
    movq %rax, %r11

    movq $1, %r9         # j = 1
.L2_j:
    cmpq %rcx, %r9
    jge .L2_end_j

    # base_ij = base_i + j*n
    movq %r11, %rax
    movq %r9, %rdx
    imulq %r13, %rdx
    addq %rdx, %rax

    movq $1, %r10        # k = 1
.L2_k:
    cmpq %rcx, %r10
    jge .L2_end_k

    # offset = base_ij + k
    movq %rax, %rdx
    addq %r10, %rdx

    # load B[off]
    movsd (%r15,%rdx,8), %xmm0

    # sum = 0
    xorpd %xmm1, %xmm1

    # add B[off+n^2]
    movq %rdx, %rsi
    addq %rbx, %rsi
    movsd (%r15,%rsi,8), %xmm2
    addsd %xmm2, %xmm1

    # add B[off-n^2]
    movq %rdx, %rsi
    subq %rbx, %rsi
    movsd (%r15,%rsi,8), %xmm2
    addsd %xmm2, %xmm1

    # add B[off+n]
    movq %rdx, %rsi
    addq %r13, %rsi
    movsd (%r15,%rsi,8), %xmm2
    addsd %xmm2, %xmm1

    # add B[off-n]
    movq %rdx, %rsi
    subq %r13, %rsi
    movsd (%r15,%rsi,8), %xmm2
    addsd %xmm2, %xmm1

    # add B[off+1]
    movq %rdx, %rsi
    incq %rsi
    movsd (%r15,%rsi,8), %xmm2
    addsd %xmm2, %xmm1

    # add B[off-1]
    movq %rdx, %rsi
    decq %rsi
    movsd (%r15,%rsi,8), %xmm2
    addsd %xmm2, %xmm1

    # sum += 2*B[off]
    addsd %xmm0, %xmm1
    addsd %xmm0, %xmm1

    # multiply by 0.125
    mulsd .LC0_125(%rip), %xmm1

    # store to A[off]
    movsd %xmm1, (%r14,%rdx,8)

    incq %r10
    jmp .L2_k
.L2_end_k:
    incq %r9
    jmp .L2_j
.L2_end_j:
    incq %r8
    jmp .L2_i
.L2_end_i:

    decq %r12
    jmp .Lt_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.LC0_125:
    .double 0.125
