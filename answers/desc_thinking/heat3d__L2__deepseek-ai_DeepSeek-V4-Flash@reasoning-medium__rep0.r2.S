.section .rodata
.LC0:
    .double 0.125
.LC1:
    .double 0.25

.text
.globl heat3d
heat3d:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B

    movq %rdi, %r15         # tsteps
    movq %rsi, %r12         # n
    movq %rdx, %rbx         # A
    movq %rcx, %rbp         # B

    # Compute nbytes = n * 8
    leaq (,%r12,8), %r13

    # Compute n2bytes = n * n * 8
    movq %r12, %rax
    imulq %r12, %rax        # n*n
    shlq $3, %rax           # n*n*8
    movq %rax, %r14

    # r8 = n-2 (loop bound)
    movq %r12, %r8
    subq $2, %r8

    # Outer loop over tsteps
.Ltloop:
    testq %r15, %r15
    jz .Ldone

    # Pass 1: compute B from A (src=A, dst=B)
    movq %rbx, %rsi
    movq %rbp, %rdi
    # inline pass macro (first instantiation)
    movq $1, %r9
.Lpass_iloop0:
    cmpq %r8, %r9
    jg .Lpass_done0
    movq $1, %r10
.Lpass_jloop0:
    cmpq %r8, %r10
    jg .Lpass_jloop_end0
    # src_base = rsi + ((i*n + j)*n)*8
    movq %r9, %rax
    imulq %r12, %rax        # i*n
    addq %r10, %rax         # i*n + j
    imulq %r13, %rax        # * nbytes
    addq %rsi, %rax
    movq %rax, %r11         # &src[i][j][0]
    movq $1, %rcx
.Lpass_kloop0:
    cmpq %r8, %rcx
    jg .Lpass_kloop_end0
    leaq (%r11,%rcx,8), %rdx   # rdx = &src[i][j][k]

    # Load center and six neighbors
    vmovsd (%rdx), %xmm0     # center
    vmovsd -8(%rdx), %xmm1   # k-1
    vmovsd 8(%rdx), %xmm2    # k+1

    movq %rdx, %rax
    subq %r14, %rax
    vmovsd (%rax), %xmm3     # i-1

    movq %rdx, %rax
    addq %r14, %rax
    vmovsd (%rax), %xmm4     # i+1

    movq %rdx, %rax
    subq %r13, %rax
    vmovsd (%rax), %xmm5     # j-1

    movq %rdx, %rax
    addq %r13, %rax
    vmovsd (%rax), %xmm6     # j+1

    # sum = xmm1+xmm2+xmm3+xmm4+xmm5+xmm6
    vaddsd %xmm2, %xmm1, %xmm7
    vaddsd %xmm4, %xmm3, %xmm8
    vaddsd %xmm6, %xmm5, %xmm9
    vaddsd %xmm8, %xmm7, %xmm7
    vaddsd %xmm9, %xmm7, %xmm7

    # result = 0.25*center + 0.125*sum
    vmovsd .LC1(%rip), %xmm10
    vmovsd .LC0(%rip), %xmm11
    vmulsd %xmm0, %xmm10, %xmm0
    vmulsd %xmm7, %xmm11, %xmm7
    vaddsd %xmm0, %xmm7, %xmm0

    # dst_ptr = rdi + (rdx - rsi)
    movq %rdx, %rax
    subq %rsi, %rax
    addq %rdi, %rax
    vmovsd %xmm0, (%rax)

    incq %rcx
    jmp .Lpass_kloop0
.Lpass_kloop_end0:
    incq %r10
    jmp .Lpass_jloop0
.Lpass_jloop_end0:
    incq %r9
    jmp .Lpass_iloop0
.Lpass_done0:

    # Pass 2: compute A from B (src=B, dst=A)
    movq %rbp, %rsi
    movq %rbx, %rdi
    # inline pass macro (second instantiation)
    movq $1, %r9
.Lpass_iloop1:
    cmpq %r8, %r9
    jg .Lpass_done1
    movq $1, %r10
.Lpass_jloop1:
    cmpq %r8, %r10
    jg .Lpass_jloop_end1
    movq %r9, %rax
    imulq %r12, %rax
    addq %r10, %rax
    imulq %r13, %rax
    addq %rsi, %rax
    movq %rax, %r11
    movq $1, %rcx
.Lpass_kloop1:
    cmpq %r8, %rcx
    jg .Lpass_kloop_end1
    leaq (%r11,%rcx,8), %rdx

    vmovsd (%rdx), %xmm0
    vmovsd -8(%rdx), %xmm1
    vmovsd 8(%rdx), %xmm2

    movq %rdx, %rax
    subq %r14, %rax
    vmovsd (%rax), %xmm3

    movq %rdx, %rax
    addq %r14, %rax
    vmovsd (%rax), %xmm4

    movq %rdx, %rax
    subq %r13, %rax
    vmovsd (%rax), %xmm5

    movq %rdx, %rax
    addq %r13, %rax
    vmovsd (%rax), %xmm6

    vaddsd %xmm2, %xmm1, %xmm7
    vaddsd %xmm4, %xmm3, %xmm8
    vaddsd %xmm6, %xmm5, %xmm9
    vaddsd %xmm8, %xmm7, %xmm7
    vaddsd %xmm9, %xmm7, %xmm7

    vmovsd .LC1(%rip), %xmm10
    vmovsd .LC0(%rip), %xmm11
    vmulsd %xmm0, %xmm10, %xmm0
    vmulsd %xmm7, %xmm11, %xmm7
    vaddsd %xmm0, %xmm7, %xmm0

    movq %rdx, %rax
    subq %rsi, %rax
    addq %rdi, %rax
    vmovsd %xmm0, (%rax)

    incq %rcx
    jmp .Lpass_kloop1
.Lpass_kloop_end1:
    incq %r10
    jmp .Lpass_jloop1
.Lpass_jloop_end1:
    incq %r9
    jmp .Lpass_iloop1
.Lpass_done1:

    decq %r15
    jmp .Ltloop

.Ldone:
    # Restore callee-saved registers (reverse push order)
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
