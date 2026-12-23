    .text
    .globl axpy
    .type axpy, @function

axpy:
    # rdi = n, rsi = x, rdx = y, xmm0 = a
    # We need to save a in a YMM register for the vector part.
    # The plan says ymm0 holds a. Let's use ymm0 for the broadcast.
    # However, we also need the original n, x, y pointers.
    
    # Registers available (caller-saved): rax, rcx, rdx, rsi, rdi, r8-r11, xmm0-xmm15, ymm0-ymm15
    # System V:
    # arg 1: rdi = n
    # arg 2: rsi = x
    # arg 3: rdx = y
    # arg 4: xmm0 = a

    # Save pointers and n to caller-saved registers
    movq    %rdi, %r8        # r8 = n
    movq    %rsi, %r10       # r10 = x
    movq    %rdx, %r11       # r11 = y

    # Broadcast a (in xmm0) to ymm0
    vbroadcastsd %xmm0, %ymm0

    # Compute vector limit: n & -4
    movq    %r8, %rax
    andq    $-4, %rax        # rax = (n / 4) * 4

    # Index counter
    xorl    %ecx, %ecx       # rcx = 0

    # Vector loop: process 4 doubles at a time
    # Loop while rcx < rax
    cmpq    %rcx, %rax
    jge     .Lscalar_start

.Lvector_loop:
    # Address for x: r10 + rcx*8
    # Address for y: r11 + rcx*8
    # Use index-based addressing
    
    # Load 4 doubles from x
    vmovupd (%r10, %rcx, 8), %ymm1
    
    # Multiply by a (ymm0)
    vmulpd  %ymm0, %ymm1, %ymm1
    
    # Load 4 doubles from y
    vmovupd (%r11, %rcx, 8), %ymm2
    
    # Add scaled x to y
    vaddpd  %ymm1, %ymm2, %ymm2
    
    # Store result back to y
    vmovupd %ymm2, (%r11, %rcx, 8)
    
    # Advance by 4
    addq    $4, %rcx
    
    # Check loop condition
    cmpq    %rcx, %rax
    jl      .Lvector_loop

.Lscalar_start:
    # Scalar loop: process remaining elements from rcx to r8
    # rcx is currently (n / 4) * 4, which is <= n
    # If n % 4 == 0, rcx == r8, so we skip the scalar loop.
    
    cmpq    %rcx, %r8
    jge     .Ldone

.Lscalar_loop:
    # Load x[rcx]
    # Multiply by a (xmm0, which still holds a in the low lane)
    # Add y[rcx]
    # Store to y[rcx]
    
    # We need to be careful: xmm0 still contains 'a' in the low 64 bits.
    # We used ymm0 for the vector part, so xmm0 is untouched.
    
    # Load x
    vmulsd  (%r10, %rcx, 8), %xmm0, %xmm1
    # Load y, add, store
    vaddsd  (%r11, %rcx, 8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r11, %rcx, 8)
    
    addq    $1, %rcx
    cmpq    %rcx, %r8
    jl      .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
