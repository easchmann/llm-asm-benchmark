    .text
    .globl scal
    .type scal, @function

scal:
    # rdi = n, rsi = x, xmm0 = a
    # Save n
    mov rdx, rdi
    
    # Compute number of elements for AVX vector part (multiples of 4)
    mov r12, rdi
    and r12, -4
    
    # Store a on stack for broadcast
    sub rsp, 16
    movq [rsp], xmm0
    
    # Broadcast a to ymm0
    vbroadcastsd ymm0, [rsp]
    
    # Vector loop: process 4 elements at a time
    mov rcx, rsi          # rcx = pointer to current position
    mov r11, r12          # r11 = remaining elements in vector part
    
    # Loop while r11 >= 4
    test r11, r11
    jz .Ltail
    
.Lvec_loop:
    vmulpd ymm1, ymm0, [rcx]
    vmovupd [rcx], ymm1
    add rcx, 32
    sub r11, 4
    cmp r11, 4
    jae .Lvec_loop
    
    # Tail: process remaining elements
    mov r11, rdx
    sub r11, r12          # r11 = n % 4
    test r11, r11
    jz .Ldone
    
.Ltail_loop:
    vmulsd xmm1, xmm0, [rcx]
    movq [rcx], xmm1
    add rcx, 8
    dec r11
    jnz .Ltail_loop
    
.Ldone:
    add rsp, 16
    vzeroupper
    ret

    .size scal, .-scal
