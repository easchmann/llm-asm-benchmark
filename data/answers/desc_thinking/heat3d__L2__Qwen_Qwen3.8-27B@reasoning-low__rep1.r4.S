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

heat3d:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12      # r12 = tsteps
    mov %rsi, %rbx      # rbx = n
    mov %rdx, %r15      # r15 = A
    mov %rcx, %r11      # r11 = B

    # r13 = stride_j = n * 8 (bytes)
    mov %rbx, %r13
    shl $3, %r13

    # r14 = stride_i = n^2 * 8 (bytes)
    mov %rbx, %r14
    imul %r13, %r14

    # rdi = 2 * stride_j = jump distance after j-loop
    lea (%r13, %r13), %rdi

    # Preload 0.125 into xmm7
    movsd .LC0, %xmm7

    test %r12, %r12
    jle .Ldone

.Ltstep:
    # ---- Pass 1: B = f(A) ----
    # Set source (A) and dest (B) pointers to element (1,1,1)
    lea (%r15, %r14), %rax       # A + stride_i
    add %r13, %rax                # + stride_j
    add $8, %rax                  # + 1 element -> (1,1,1)

    lea (%r11, %r14), %rcx       # B + stride_i
    add %r13, %rcx                # + stride_j
    add $8, %rcx                  # + 1 element -> (1,1,1)

    mov %rbx, %r10
    sub $2, %r10
.Lpi1:
    mov %r10, %r9
.Lpj1:
    mov %r9, %r8
.Lpk1:
    movsd (%rax), %xmm0           # center A(i,j,k)
    movsd -8(%rax), %xmm1        # k-1: A(i,j,k-1)
    movsd 8(%rax), %xmm2         # k+1: A(i,j,k+1)
    movsd (%rax,%r13), %xmm3     # j+1: A(i,j+1,k)
    mov %rax, %rdx
    sub %r13, %rdx
    movsd (%rdx), %xmm4          # j-1: A(i,j-1,k)
    movsd (%rax,%r14), %xmm5     # i+1: A(i+1,j,k)
    mov %rax, %rdx
    sub %r14, %rdx
    movsd (%rdx), %xmm6          # i-1: A(i-1,j,k)

    # sum6 = (k-1+k+1) + (j-1+j+1) + (i-1+i+1)
    addsd %xmm1, %xmm2           # xmm2 = (k-1)+(k+1)
    addsd %xmm4, %xmm3           # xmm3 = (j-1)+(j+1)
    addsd %xmm6, %xmm5           # xmm5 = (i-1)+(i+1)
    addsd %xmm2, %xmm3           # xmm3 = kpair + jpair
    addsd %xmm5, %xmm3           # xmm3 = sum6

    # result = 0.125*(sum6 + 2*center) = center + 0.125*(sum6 - 6*center)
    addsd %xmm0, %xmm3
    addsd %xmm0, %xmm3
    mulsd %xmm7, %xmm3
    movsd %xmm3, (%rcx)

    add $8, %rax
    add $8, %rcx
    dec %r8
    jnz .Lpk1

    # Advance from (i, j, n-1) to (i, j+1, 1): distance = 2 elements
    add $16, %rax
    add $16, %rcx
    dec %r9
    jnz .Lpj1

    # Advance from (i, n-1, 1) to (i+1, 1, 1): distance = 2n elements
    add %rdi, %rax
    add %rdi, %rcx
    dec %r10
    jnz .Lpi1

    # ---- Pass 2: A = f(B) ----
    lea (%r11, %r14), %rax       # B + stride_i
    add %r13, %rax                # + stride_j
    add $8, %rax                  # -> (1,1,1)

    lea (%r15, %r14), %rcx       # A + stride_i
    add %r13, %rcx                # + stride_j
    add $8, %rcx                  # -> (1,1,1)

    mov %rbx, %r10
    sub $2, %r10
.Lpi2:
    mov %r10, %r9
.Lpj2:
    mov %r9, %r8
.Lpk2:
    movsd (%rax), %xmm0
    movsd -8(%rax), %xmm1
    movsd 8(%rax), %xmm2
    movsd (%rax,%r13), %xmm3
    mov %rax, %rdx
    sub %r13, %rdx
    movsd (%rdx), %xmm4
    movsd (%rax,%r14), %xmm5
    mov %rax, %rdx
    sub %r14, %rdx
    movsd (%rdx), %xmm6

    addsd %xmm1, %xmm2
    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm2, %xmm3
    addsd %xmm5, %xmm3

    addsd %xmm0, %xmm3
    addsd %xmm0, %xmm3
    mulsd %xmm7, %xmm3
    movsd %xmm3, (%rcx)

    add $8, %rax
    add $8, %rcx
    dec %r8
    jnz .Lpk2

    add $16, %rax
    add $16, %rcx
    dec %r9
    jnz .Lpj2

    add %rdi, %rax
    add %rdi, %rcx
    dec %r10
    jnz .Lpi2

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
