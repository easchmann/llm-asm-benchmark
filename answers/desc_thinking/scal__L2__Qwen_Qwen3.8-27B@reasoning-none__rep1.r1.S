    .text
    .globl scal
    .type scal, @function
scal:
    # System V x86-64 calling convention:
    # rdi = n (long)
    # xmm0 = a (double)
    # rdx = x (double *)
    
    mov     rax, rdi          # rax = n
    test    rax, rax
    je      .Ldone            # if n == 0, return
    
    mov     rcx, rdx          # rcx = x
    
    # Broadcast a to ymm0
    # vbroadcastsd ymm0, xmm0
    # In AT&T syntax: dst, src
    vbroadcastsd  ymm0, xmm0   # ymm0 = {a, a, a, a}
    
    # Main loop: process 4 doubles at a time
.Lloop4:
    cmp     rax, 4
    jl      .Lend4            # if rax < 4, go to remainder
    
    # Unaligned load, multiply, store
    vmovupd ymm1, (rcx)       # load 4 doubles
    vmulpd  ymm1, ymm0        # multiply by a
    vmovupd ymm1, (rcx)       # store back
    
    add     rcx, 32           # 4 * 8 = 32 bytes
    sub     rax, 4
    jmp     .Lloop4

.Lend4:
    # Handle remaining elements (0-3)
    # Use scalar SSE operations
    
    # Process up to 3 remaining elements one at a time
    # We know rax < 4 here, so rax is 0, 1, 2, or 3
    
    # Check if rax >= 1
    cmp     rax, 1
    jb      .Ldone
    
    movsd   xmm1, (rcx)
    mulsd   xmm1, xmm0
    movsd   (rcx), xmm1
    add     rcx, 8
    sub     rax, 1
    
    # Check if rax >= 1
    cmp     rax, 1
    jb      .Ldone
    
    movsd   xmm1, (rcx)
    mulsd   xmm1, xmm0
    movsd   (rcx), xmm1
    add     rcx, 8
    sub     rax, 1
    
    # Check if rax >= 1
    cmp     rax, 1
    jb      .Ldone
    
    movsd   xmm1, (rcx)
    mulsd   xmm1, xmm0
    movsd   (rcx), xmm1
    add     rcx, 8
    sub     rax, 1

.Ldone:
    ret
    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
