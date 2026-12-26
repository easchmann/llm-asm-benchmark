.text
.globl jacobi1d
.type jacobi1d, @function

jacobi1d:
    # Arguments (System V ABI):
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    # Prologue: save callee-saved registers we will use
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp
    movq %rsp, %rbp

    # Save A and B base pointers in callee-saved regs
    movq %rdx, %r12   # r12 = A_base
    movq %rcx, %r13   # r13 = B_base
    movq %rsi, %r14   # r14 = n
    movq %rdi, %r15   # r15 = tsteps

    # Compute number of interior elements: n - 2
    leaq -2(%r14), %r8  # r8 = n - 2

    # If no interior elements, just return
    testq %r8, %r8
    jle .epilogue

    # Load constant 1/3.0
    movsd .Lconst_1_3(,%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0  # ymm0 = [1/3, 1/3, 1/3, 1/3]

    # Outer loop counter
    xorq %r9, %r9   # r9 = current step

.Lstep_loop:
    cmpq %r9, %r15
    jge .epilogue

    # ---- Forward sweep: A -> B ----
    # dst starts at B[1], src starts at A[0]
    leaq 8(%r13), %rdx   # rdx = B + 8
    movq %r12, %rsi      # rsi = A
    movq %r8, %rcx       # rcx = n - 2 (remaining)

.Lfwd_vec:
    cmpq $4, %rcx
    jl .Lfwd_scalar

    vmovupd 0(%rsi), %ymm1
    vmovupd 8(%rsi), %ymm2
    vmovupd 16(%rsi), %ymm3

    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, 0(%rdx)

    addq $32, %rsi
    addq $32, %rdx
    subq $4, %rcx
    jmp .Lfwd_vec

.Lfwd_scalar:
.Lfwd_scalar_loop:
    testq %rcx, %rcx
    jle .Lbwd_setup

    movsd 0(%rsi), %xmm1
    movsd 8(%rsi), %xmm2
    movsd 16(%rsi), %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    mulsd .Lconst_1_3(,%rip), %xmm1
    movsd %xmm1, 0(%rdx)

    addq $8, %rsi
    addq $8, %rdx
    subq $1, %rcx
    jmp .Lfwd_scalar_loop

.Lbwd_setup:
    # ---- Backward sweep: B -> A ----
    leaq 8(%r13), %rsi   # rsi = B + 8 (source)
    leaq 8(%r12), %rdx   # rdx = A + 8 (destination)
    movq %r8, %rcx       # rcx = n - 2

.Lbwd_vec:
    cmpq $4, %rcx
    jl .Lbwd_scalar

    vmovupd 0(%rsi), %ymm1
    vmovupd 8(%rsi), %ymm2
    vmovupd 16(%rsi), %ymm3

    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, 0(%rdx)

    addq $32, %rsi
    addq $32, %rdx
    subq $4, %rcx
    jmp .Lbwd_vec

.Lbwd_scalar:
.Lbwd_scalar_loop:
    testq %rcx, %rcx
    jle .Lstep_end

    movsd 0(%rsi), %xmm1
    movsd 8(%rsi), %xmm2
    movsd 16(%rsi), %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    mulsd .Lconst_1_3(,%rip), %xmm1
    movsd %xmm1, 0(%rdx)

    addq $8, %rsi
    addq $8, %rdx
    subq $1, %rcx
    jmp .Lbwd_scalar_loop

.Lstep_end:
    incq %r9
    jmp .Lstep_loop

.epilogue:
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret

.section .rodata
.align 8
.Lconst_1_3:
    .quad 0x3FC3333333333333  # 1/3.0
