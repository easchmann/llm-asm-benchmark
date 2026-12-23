    .section .data
    .align 8
three:
    .double 3.0

    .section .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    pushq %r12
    pushq %r13
    pushq %r14

    movq  %rdi, %r8        # r8 = tsteps
    movq  %rsi, %r9        # r9 = n
    movq  %rdx, %r12       # r12 = A
    movq  %rcx, %r13       # r13 = B

    # last index to update = n-2
    movq  %r9, %r11
    subq  $2, %r11

    movsd three(%rip), %xmm1   # xmm1 = 3.0 (kept constant across the loops)

    xorq  %r14, %r14           # r14 = current time step

.Ltstep:
    cmpq  %r8, %r14
    jge   .Ldone

    # ---- B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for i = 1 .. n-2 ----
    movq  $1, %r10
.LloopB:
    cmpq  %r11, %r10
    jg    .LendB
    movsd -8(%r12,%r10,8), %xmm0
    addsd (%r12,%r10,8), %xmm0
    addsd 8(%r12,%r10,8), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, (%r13,%r10,8)
    incq  %r10
    jmp   .LloopB
.LendB:

    # ---- A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for i = 1 .. n-2 ----
    movq  $1, %r10
.LloopA:
    cmpq  %r11, %r10
    jg    .LendA
    movsd -8(%r13,%r10,8), %xmm0
    addsd (%r13,%r10,8), %xmm0
    addsd 8(%r13,%r10,8), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, (%r12,%r10,8)
    incq  %r10
    jmp   .LloopA
.LendA:

    incq  %r14
    jmp   .Ltstep

.Ldone:
    popq  %r14
    popq  %r13
    popq  %r12
    ret

    .size jacobi1d, .-jacobi1d
