    .text
    .globl scal
    .type scal, @function

scal:
    // System V: rdi = n, xmm0 = a, rsi = x
    // Save original a from xmm0 before we modify it
    movsd %xmm0, -8(%rsp)      // store a on stack
    sub $8, %rsp               // allocate space
    
    // Handle small n (n < 4) with scalar loop
    cmp $4, %rdi
    jl .Lsmall
    
    // Broadcast a into ymm0 for AVX2 processing
    vbroadcastsd -8(%rsp), %ymm0   // load a from stack and broadcast
    
    // Process 4 elements at a time
    xor %rax, %rax              // index counter
    mov %rdi, %rcx              // rcx = n
    shr $2, %rcx                // rcx = n/4
    test %rcx, %rcx
    jz .Lremainder
    
.Lloop:
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rax,8)
    add $4, %rax
    dec %rcx
    jnz .Lloop
    
.Lremainder:
    // Remaining elements: rdi - rax
    mov %rdi, %rcx
    sub %rax, %rcx
    test %rcx, %rcx
    jz .Ldone
    
    // Load original a from stack for scalar processing
    movsd -8(%rsp), %xmm0
    jmp .Lsmall_loop_with_count
    
    // Handle n < 4 directly
.Lsmall:
    test %rdi, %rdi
    jz .Ldone
    mov $0, %rax
.Lsmall_loop:
    movsd (%rsi,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi,%rax,8)
    inc %rax
    cmp %rdi, %rax
    jl .Lsmall_loop
    jmp .Ldone

.Lsmall_loop_with_count:
    // rcx = remaining count, rax = current offset
.Lremainder_loop:
    movsd (%rsi,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi,%rax,8)
    inc %rax
    dec %rcx
    jnz .Lremainder_loop

.Ldone:
    add $8, %rsp               // restore stack
    vzeroupper
    ret

    .size scal, .-scal
