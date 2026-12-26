.section .rodata
.align 32
.LC1:
    .double 0.3333333333333333333333333333333333333333
    .double 0.3333333333333333333333333333333333333333
    .double 0.3333333333333333333333333333333333333333
    .double 0.3333333333333333333333333333333333333333

.text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save parameters in callee-saved registers
    movq %rdi, %r12          # tsteps
    movq %rsi, %r13          # n
    movq %rdx, %r14          # A
    movq %rcx, %r15          # B

    # Load 1/3 constants
    vmovupd .LC1(%rip), %ymm3
    vmovsd  .LC1(%rip), %xmm4

    # Precompute loop limits
    movq %r13, %rax
    subq $5, %rax            # n-5 (max i for vector loop)
    movq %rax, %r9
    movq %r13, %rax
    subq $2, %rax            # n-2 (last interior index)
    movq %rax, %r10

    # Outer loop counter (t = 0)
    xorl %ebx, %ebx

.L_tloop:
    cmpq %r12, %rbx
    jge .L_done

    # ----- Update B from A -----
    movq $1, %r8             # i = 1
    cmpq $1, %r9
    jl .L_B_scalar_tail      # if n-5 < 1, skip vector loop

.L_B_vec_loop:
    # compute base = A + (i-1)*8
    leaq -8(%r14,%r8,8), %r11
    vmovupd (%r11), %ymm0    # A[i-1 .. i+2]
    vmovupd 8(%r11), %ymm1   # A[i   .. i+3]
    vmovupd 16(%r11), %ymm2  # A[i+1 .. i+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r15,%r8,8)   # B[i .. i+3]
    addq $4, %r8
    cmpq %r9, %r8
    jle .L_B_vec_loop

.L_B_scalar_tail:
    cmpq %r10, %r8
    jg .L_B_done
.L_B_scalar:
    vmovsd -8(%r14,%r8,8), %xmm0  # A[i-1]
    vmovsd (%r14,%r8,8), %xmm1    # A[i]
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd 8(%r14,%r8,8), %xmm1   # A[i+1]
    vaddsd %xmm1, %xmm0, %xmm0
    vmulsd %xmm4, %xmm0, %xmm0
    vmovsd %xmm0, (%r15,%r8,8)    # B[i]
    incq %r8
    cmpq %r10, %r8
    jle .L_B_scalar
.L_B_done:

    # ----- Update A from B (B is now updated) -----
    movq $1, %r8             # i = 1
    cmpq $1, %r9
    jl .L_A_scalar_tail

.L_A_vec_loop:
    # compute base = B + (i-1)*8
    leaq -8(%r15,%r8,8), %r11
    vmovupd (%r11), %ymm0    # B[i-1 .. i+2]
    vmovupd 8(%r11), %ymm1   # B[i   .. i+3]
    vmovupd 16(%r11), %ymm2  # B[i+1 .. i+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%r8,8)   # A[i .. i+3]
    addq $4, %r8
    cmpq %r9, %r8
    jle .L_A_vec_loop

.L_A_scalar_tail:
    cmpq %r10, %r8
    jg .L_A_done
.L_A_scalar:
    vmovsd -8(%r15,%r8,8), %xmm0  # B[i-1]
    vmovsd (%r15,%r8,8), %xmm1    # B[i]
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd 8(%r15,%r8,8), %xmm1   # B[i+1]
    vaddsd %xmm1, %xmm0, %xmm0
    vmulsd %xmm4, %xmm0, %xmm0
    vmovsd %xmm0, (%r14,%r8,8)    # A[i]
    incq %r8
    cmpq %r10, %r8
    jle .L_A_scalar
.L_A_done:

    incq %rbx
    jmp .L_tloop

.L_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size jacobi1d, .-jacobi1d
