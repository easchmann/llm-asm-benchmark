    .file "heat3d.S"
    .text
    .code64
    .globl heat3d
    .type heat3d, @function

    .section .rodata
    .align 8
.LC0:
    .double 0.125

    .section .text
    .align 16

.macro pass SRC, DST
    # Set up initial pointers to element (1,1,1) = offset stride_i + stride_j + 8
    lea (%\SRC, %r14), %rax
    add %r13, %rax
    add $8, %rax
    lea (%\DST, %r14), %rcx
    add %r13, %rcx
    add $8, %rcx

    mov %rbx, %r10
    sub $2, %r10
.Lpi_\@:
    mov %r10, %r9
.Lpj_\@:
    mov %r9, %r8
.Lpk_\@:
    # Load center and k-neighbors
    movsd (%rax), %xmm0            # center
    movsd -8(%rax), %xmm1          # k-1
    movsd 8(%rax), %xmm2           # k+1
    addsd %xmm1, %xmm2             # k-1 + k+1

    # j-neighbors
    movsd (%rax, %r13), %xmm3      # j+1  (rax + stride_j)
    mov %rax, %rdx
    sub %r13, %rdx
    movsd (%rdx), %xmm4            # j-1
    addsd %xmm3, %xmm4             # j+1 + j-1
    addsd %xmm2, %xmm4             # 4-neighbor sum

    # i-neighbors
    movsd (%rax, %r14), %xmm3      # i+1  (rax + stride_i)
    mov %rax, %rdx
    sub %r14, %rdx
    movsd (%rdx), %xmm5            # i-1
    addsd %xmm3, %xmm5             # i+1 + i-1
    addsd %xmm4, %xmm5             # 6-neighbor sum

    # result = 0.125 * (6-neighbor sum + 2*center)
    addsd %xmm0, %xmm5
    addsd %xmm0, %xmm5
    mulsd .LC0, %xmm5
    movsd %xmm5, (%rcx)

    add $8, %rax
    add $8, %rcx
    dec %r8
    jnz .Lpk_\@

    # After k loop: advance from (i,j,n-1) to (i,j+1,1), distance = 2 elements = 16 bytes
    add $16, %rax
    add $16, %rcx
    dec %r9
    jnz .Lpj_\@

    # After j loop: advance from (i,n-1,1) to (i+1,1,1), distance = 2*n elements
    add %rdi, %rax
    add %rdi, %rcx
    dec %r10
    jnz .Lpi_\@
.endm

heat3d:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Save arguments to callee-saved / available registers
    mov %rdi, %r12      # r12 = tsteps
    mov %rsi, %rbx      # rbx = n
    mov %rdx, %r15      # r15 = A
    mov %rcx, %r11      # r11 = B

    # r13 = stride_j = n * 8
    mov %rbx, %r13
    shl $3, %r13

    # r14 = stride_i = n * stride_j = n^2 * 8
    mov %rbx, %r14
    imul %r13, %r14

    # rdi = jump after j-loop = 2 * stride_j
    lea (%r13, %r13), %rdi

    test %r12, %r12
    jle .Ldone

.Ltstep:
    pass r15, r11       # B = f(A)
    pass r11, r15       # A = f(B)

    dec %r12
    jnz .Ltstep

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size heat3d, .-heat3d
