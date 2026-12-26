/* jacobi1d implementation for x86-64 Linux, AT&T syntax */

.globl jacobi1d
.type jacobi1d, @function

.section .rodata
.align 8
L_C3:
    .double 3.0

.text
jacobi1d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r15            # tsteps
    movq %rsi, %r14            # n
    movq %rdx, %r12            # A
    movq %rcx, %r13            # B

    movsd L_C3(%rip), %xmm1    # constant 3.0

.L_tloop:
    testq %r15, %r15
    jz .L_done

    leaq -2(%r14), %r11        # n-2

    # ---- Update B from A ----
    movq $1, %rax
    cmpq %r11, %rax
    jg .L_skipB

.L_Bloop:
    movsd (%r12,%rax,8), %xmm0     # A[i]
    addsd -8(%r12,%rax,8), %xmm0   # A[i-1]
    addsd 8(%r12,%rax,8), %xmm0    # A[i+1]
    divsd %xmm1, %xmm0
    movsd %xmm0, (%r13,%rax,8)     # B[i]
    incq %rax
    cmpq %r11, %rax
    jle .L_Bloop

.L_skipB:

    # ---- Update A from B ----
    movq $1, %rax
    cmpq %r11, %rax
    jg .L_skipA

.L_Aloop:
    movsd (%r13,%rax,8), %xmm0     # B[i]
    addsd -8(%r13,%rax,8), %xmm0   # B[i-1]
    addsd 8(%r13,%rax,8), %xmm0    # B[i+1]
    divsd %xmm1, %xmm0
    movsd %xmm0, (%r12,%rax,8)     # A[i]
    incq %rax
    cmpq %r11, %rax
    jle .L_Aloop

.L_skipA:

    decq %r15
    jmp .L_tloop

.L_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
