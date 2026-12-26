/*
 * scal - scalar multiplication of a double array
 * 
 * System V x86-64 calling convention:
 *   rdi = n (number of elements)
 *   rsi = a (double scalar, passed as 64-bit bit pattern)
 *   rdx = x (pointer to array of doubles)
 */

    .text
    .globl scal
    .type scal, @function

scal:
    # Load scalar 'a' from rsi into xmm0
    # rsi contains the bit pattern of the double
    vmovq    xmm0, rsi
    
    # Broadcast the scalar into ymm0 (all 4 lanes contain 'a')
    vbroadcastsd ymm0, xmm0
    
    # Main vectorized loop: process 4 doubles at a time using YMM registers
    # rdi = remaining count, rdx = current pointer
    
    # Check if we can do at least one AVX iteration (need 4 elements)
    cmp      rdi, $4
    jb       .Lremainder   # Jump to remainder handling if less than 4
    
.Lloop:
    # Load 4 doubles from memory
    vmovupd  ymm1, [rdx]
    
    # Multiply each element by the scalar
    vmulpd   ymm1, ymm1, ymm0
    
    # Store back to memory
    vmovupd  [rdx], ymm1
    
    # Advance pointer by 32 bytes (4 doubles * 8 bytes)
    add      rdx, $32
    
    # Decrement count by 4
    sub      rdi, $4
    
    # Check if we can do another iteration
    cmp      rdi, $4
    jge      .Lloop
    
.Lremainder:
    # Handle remaining 1-3 elements with scalar operations
    # rdi is now 0, 1, 2, or 3
    
    # Check if 3 elements remain
    cmp      rdi, $3
    jne      .Lrem2
    
.Lrem3:
    # Process one double
    movsd    xmm1, [rdx]
    mulsd    xmm1, xmm0
    movsd    [rdx], xmm1
    add      rdx, $8
    sub      rdi, $1
    jmp      .Lrem2
    
.Lrem2:
    # Check if 2 elements remain (or fall through from rem3)
    cmp      rdi, $2
    jne      .Lrem1
    
    # Process one double
    movsd    xmm1, [rdx]
    mulsd    xmm1, xmm0
    movsd    [rdx], xmm1
    add      rdx, $8
    sub      rdi, $1
    jmp      .Lrem1
    
.Lrem1:
    # Check if 1 element remains (or fall through from rem2)
    test     rdi, rdi
    jz       .Ldone
    
    # Process one double
    movsd    xmm1, [rdx]
    mulsd    xmm1, xmm0
    movsd    [rdx], xmm1
    add      rdx, $8
    
.Ldone:
    ret

    .size scal, .-scal
