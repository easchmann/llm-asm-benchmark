    .text
    .globl scal
    .type scal, @function

scal:
    # rdi = n, rsi = x, xmm0 = a
    # Save n
    movq %rdi, %rdx
    
    # Compute number of elements for AVX vector part (multiples of 4)
    movq %rdi, %r12
    andq $-4, %r12
    
    # Store a on stack for broadcast
    subq $16, %rsp
    movsd %xmm0, (%rsp)
    
    # Broadcast a to ymm0
    vbroadcastsd (%rsp), %ymm0
    
    # Vector loop: process 4 elements at a time
    movq %rsi, %rcx          # rcx = pointer to current position
    movq %r12, %r11          # r11 = remaining elements in vector part
    
    # Loop while r11 >= 4
    testq %r11, %r11
    jz .Ltail

.Lvec_loop:
    vmulpd (%rcx), %ymm0, %ymm1
    vmovupd %ymm1, (%rcx)
    addq $32, %rcx
    subq $4, %r11
    cmpq $4, %r11
    jae .Lvec_loop
    
    # Tail: process remaining elements
    movq %rdx, %r11
    subq %r12, %r11          # r11 = n % 4
    testq %r11, %r11
    jz .Ldone

.Ltail_loop:
    vmulsd (%rcx), %xmm0, %xmm1
    movsd %xmm1, (%rcx)
    addq $8, %rcx
    decq %r11
    jnz .Ltail_loop

.Ldone:
    addq $16, %rsp
    vzeroupper
    ret

    .size scal, .-scal
