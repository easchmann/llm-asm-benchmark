.section .rodata
.align 32
one_third:
    .double 0.33333333333333331

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments (System V AMD64):
    #   rdi = tsteps
    #   rsi = n
    #   rdx = A
    #   rcx = B
    movq    %rdi, %rbx        # tsteps
    movq    %rsi, %rbp        # n
    movq    %rdx, %r12        # A
    movq    %rcx, %r13        # B

    # limit = n-2 (last interior index)
    leaq    -2(%rbp), %r15    # r15 = limit

    # Broadcast 1/3 to all lanes of ymm4
    vbroadcastsd one_third(%rip), %ymm4

.outer_loop:
    # ---------- First inner loop: B[i] = (A[i-1]+A[i]+A[i+1])/3 ----------
    movq    $1, %r14          # i = 1
    leaq    -3(%r15), %r10    # vector_limit = limit - 3
    cmpq    %r14, %r10
    jl      .scalar_B_loop    # if 1 > vector_limit, skip vector loop

.vector_B_loop:
    # Load three overlapping vectors from A
    vmovupd (%r12,%r14,8), %ymm1          # A[i]
    vmovupd -8(%r12,%r14,8), %ymm0        # A[i-1]
    vmovupd 8(%r12,%r14,8), %ymm2         # A[i+1]

    vaddpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r13,%r14,8)          # store to B[i]

    addq    $4, %r14
    cmpq    %r14, %r10
    jge     .vector_B_loop

.scalar_B_loop:
    cmpq    %r14, %r15
    jl      .done_B_loop

.scalar_B_loop_body:
    movsd   -8(%r12,%r14,8), %xmm0        # A[i-1]
    movsd   (%r12,%r14,8), %xmm1          # A[i]
    movsd   8(%r12,%r14,8), %xmm2         # A[i+1]
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   %xmm4, %xmm0                  # multiply by 1/3 (low 64 bits of xmm4)
    movsd   %xmm0, (%r13,%r14,8)          # B[i]
    incq    %r14
    cmpq    %r14, %r15
    jge     .scalar_B_loop_body

.done_B_loop:
    # ---------- Second inner loop: A[i] = (B[i-1]+B[i]+B[i+1])/3 ----------
    movq    $1, %r14
    cmpq    %r14, %r10
    jl      .scalar_A_loop

.vector_A_loop:
    vmovupd (%r13,%r14,8), %ymm1          # B[i]
    vmovupd -8(%r13,%r14,8), %ymm0        # B[i-1]
    vmovupd 8(%r13,%r14,8), %ymm2         # B[i+1]

    vaddpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r12,%r14,8)          # store to A[i]

    addq    $4, %r14
    cmpq    %r14, %r10
    jge     .vector_A_loop

.scalar_A_loop:
    cmpq    %r14, %r15
    jl      .done_A_loop

.scalar_A_loop_body:
    movsd   -8(%r13,%r14,8), %xmm0        # B[i-1]
    movsd   (%r13,%r14,8), %xmm1          # B[i]
    movsd   8(%r13,%r14,8), %xmm2         # B[i+1]
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   %xmm4, %xmm0
    movsd   %xmm0, (%r12,%r14,8)          # A[i]
    incq    %r14
    cmpq    %r14, %r15
    jge     .scalar_A_loop_body

.done_A_loop:
    decq    %rbx
    jnz     .outer_loop

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi1d, .-jacobi1d
