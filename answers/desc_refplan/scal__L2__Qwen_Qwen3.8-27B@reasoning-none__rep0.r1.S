    .text
    .globl scal
    .type scal, @function

scal:
    # rdi = n, rsi = x, xmm0 = a
    # Save n
    movq rdx, rdi
    
    # Compute number of elements for AVX vector part (multiples of 4)
    movq r12, rdi
    andq r12, $-4
    
    # Store a on stack for broadcast
    subq $16, rsp
    movq [rsp], xmm0
    
    # Broadcast a to ymm0
    vbroadcastsd ymm0, [rsp]
    
    # Vector loop: process 4 elements at a time
    movq rcx, rsi          # rcx = pointer to current position
    movq r11, r12          # r11 = remaining elements in vector part
    
    # Loop while r11 >= 4
    testq r11, r11
    jz .Ltail

.Lvec_loop:
    vmulpd ymm1, ymm0, (rcx)
    vmovupd (rcx), ymm1
    addq $32, rcx
    subq $4, r11
    cmpq $4, r11
    jae .Lvec_loop
    
    # Tail: process remaining elements
    movq r11, rdx
    subq r12, r11          # r11 = n % 4
    testq r11, r11
    jz .Ldone

.Ltail_loop:
    vmulsd xmm1, xmm0, (rcx)
    movq (rcx), xmm1
    addq $8, rcx
    decq r11
    jnz .Ltail_loop

.Ldone:
    addq $16, rsp
    vzeroupper
    ret

    .size scal, .-scal
