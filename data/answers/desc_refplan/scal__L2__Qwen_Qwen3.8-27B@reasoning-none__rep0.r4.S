    .text
    .globl scal
    .type scal, @function

scal:
    # rdi = n, rsi = x, xmm0 = a
    # Save n
    movq %rdi, %rdx

    # Compute number of elements for AVX vector part (multiples of 4)
    movq %rdi, %rax
    andq $-4, %rax

    # Store a on stack for broadcast
    subq $16, %rsp
    movsd %xmm0, (%rsp)

    # Broadcast a to ymm0
    vbroadcastsd (%rsp), %ymm0

    # Vector loop: process 4 elements at a time
    movq %rsi, %rcx          # rcx = pointer to current position
    movq %rax, %r8           # r8 = remaining elements in vector part

    # Check if there are any vector elements to process
    testq %r8, %r8
    jz .Ltail

.Lvec_loop:
    vmulpd (%rcx), %ymm0, %ymm1
    vmovupd %ymm1, (%rcx)
    addq $32, %rcx
    subq $4, %r8
    cmpq $4, %r8
    jae .Lvec_loop

    # Tail: process remaining elements
    movq %rdx, %r8
    subq %rax, %r8           # r8 = n % 4
    testq %r8, %r8
    jz .Ldone

.Ltail_loop:
    vmulsd (%rcx), %xmm0, %xmm1
    movsd %xmm1, (%rcx)
    addq $8, %rcx
    decq %r8
    jnz .Ltail_loop

.Ldone:
    addq $16, %rsp
    vzeroupper
    ret

.Ltail:
    # Skip vector loop, go directly to tail
    movq %rsi, %rcx          # rcx = pointer to current position (start of x)
    movq %rdx, %r8           # r8 = n (all elements are in the tail)
    testq %r8, %r8
    jz .Ldone

.Ltail_loop2:
    vmulsd (%rcx), %xmm0, %xmm1
    movsd %xmm1, (%rcx)
    addq $8, %rcx
    decq %r8
    jnz .Ltail_loop2

    jmp .Ldone

    .size scal, .-scal
