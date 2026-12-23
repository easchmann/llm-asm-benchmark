.code64
.text
.globl jacobi1d
.type jacobi1d, @function

jacobi1d:
    pushq  rbp
    pushq  rbx
    pushq  r12
    pushq  r13
    pushq  r14
    pushq  r15

    movq   r12, rdx            # r12 = A
    movq   r13, rcx            # r13 = B

    # r15 = count = n - 2
    leaq   r15, [rsi - 2]
    # rbx = (count - 1) / 4  (number of vector groups)
    leaq   rbx, [r15 - 1]
    shrq   rbx, 2
    # r14 = count - 4*rbx  (number of scalar tail elements)
    leaq   r14, [r15 - rbx*4]

    movupd xmm5, .Lthree4(%rip)

.outer:
    # ===== Pass 1: A -> B =====
    leaq   rsi, [r12 + 8]     # rsi = &A[1]
    leaq   rdx, [r13 + 8]     # rdx = &B[1]
    movq   rax, rbx
    jz     .a2b_tail

.a2b_vec:
    movupd xmm0, [rsi - 8]    # [A[i-1], A[i],   A[i+1], A[i+2]]
    movupd xmm1, [rsi]        # [A[i],   A[i+1], A[i+2], A[i+3]]
    movupd xmm2, [rsi + 8]    # [A[i+1], A[i+2], A[i+3], A[i+4]]

    addpd  xmm0, xmm1
    addpd  xmm0, xmm2
    divpd  xmm0, xmm5
    movupd [rdx], xmm0

    addq   rsi, 32
    addq   rdx, 32
    decq   rax
    jnz    .a2b_vec

.a2b_tail:
    movq   rax, r14
    jz     .pass2
.a2b_scalar:
    movsd  xmm0, [rsi - 8]
    addsd  xmm0, [rsi]
    addsd  xmm0, [rsi + 8]
    divsd  xmm0, .Lthree(%rip)
    movsd  [rdx], xmm0
    addq   rsi, 8
    addq   rdx, 8
    decq   rax
    jnz    .a2b_scalar

    # ===== Pass 2: B -> A =====
.pass2:
    leaq   rsi, [r13 + 8]     # rsi = &B[1]
    leaq   rdx, [r12 + 8]     # rdx = &A[1]
    movq   rax, rbx
    jz     .b2a_tail

.b2a_vec:
    movupd xmm0, [rsi - 8]
    movupd xmm1, [rsi]
    movupd xmm2, [rsi + 8]

    addpd  xmm0, xmm1
    addpd  xmm0, xmm2
    divpd  xmm0, xmm5
    movupd [rdx], xmm0

    addq   rsi, 32
    addq   rdx, 32
    decq   rax
    jnz    .b2a_vec

.b2a_tail:
    movq   rax, r14
    jz     .end_outer
.b2a_scalar:
    movsd  xmm0, [rsi - 8]
    addsd  xmm0, [rsi]
    addsd  xmm0, [rsi + 8]
    divsd  xmm0, .Lthree(%rip)
    movsd  [rdx], xmm0
    addq   rsi, 8
    addq   rdx, 8
    decq   rax
    jnz    .b2a_scalar

.end_outer:
    decq   rdi
    jnz    .outer

    popq   r15
    popq   r14
    popq   r13
    popq   r12
    popq   rbx
    popq   rbp
    ret
    .size jacobi1d, .-jacobi1d

.section .rodata
.align 16
.Lthree4:
    .double 3.0, 3.0, 3.0, 3.0
.Lthree:
    .double 3.0
