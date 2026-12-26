    .text
    .globl axpy
    .type axpy, @function
axpy:
    # rdi = n
    # rsi = a (in xmm0 actually? No, in System V, first 6 integer args in rdi, rsi, rdx, rcx, r8, r9; first 8 floating point args in xmm0, xmm1, xmm2, xmm3, xmm4, xmm5, xmm6, xmm7)
    # But wait: the signature is void axpy(long n, double a, const double *x, double *y)
    # So: rdi = n, xmm0 = a, rsi = x, rdi? No.
    # Let me re-check System V ABI:
    # Integer/pointer args: rdi, rsi, rdx, rcx, r8, r9
    # Floating point args: xmm0, xmm1, xmm2, xmm3, xmm4, xmm5, xmm6, xmm7
    # Arguments are assigned in order. For each argument, if it's a floating point scalar, it goes in the next available xmm register. If it's an integer/pointer, it goes in the next available integer register.
    # 
    # arg1: long n -> integer -> rdi
    # arg2: double a -> floating point -> xmm0
    # arg3: const double *x -> pointer -> rsi
    # arg4: double *y -> pointer -> rdx
    #
    # So: rdi = n, xmm0 = a, rsi = x, rdx = y

    # Save callee-saved registers we'll use
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    # rdi = n
    # xmm0 = a
    # rsi = x
    # rdx = y
    
    # We'll use:
    # rbx = n
    # r12 = x pointer
    # r13 = y pointer
    # r14 = remaining count
    # r15 = loop counter or temporary
    
    mov     %rdi, %rbx      # rbx = n
    movq    %rsi, %r12      # r12 = x
    movq    %rdx, %r13      # r13 = y
    
    # Check if n is small (less than 4)
    cmp     $4, %rbx
    jl      .Lsmall
    
    # For n >= 4, we can use AVX to process 4 doubles at a time
    # Load 'a' into all 4 elements of a YMM register
    # We need to broadcast 'a' to all 4 lanes
    
    # movapd to load 2 doubles from xmm0
    # We need to replicate a to all 4 lanes
    
    # Use vbroadcastsd to broadcast the scalar double in xmm0 to all 4 lanes of ymm
    vbroadcastsd    %xmm0, %ymm0   # ymm0 = [a, a, a, a]
    
    # Process in chunks of 4
    # r14 = number of elements to process in chunks of 4
    mov     %rbx, %r14
    and     $-4, %r14              # r14 = n & ~3
    
    # r15 = number of remaining elements after the chunk
    mov     %rbx, %r15
    sub     %r14, %r15              # r15 = n % 4
    
    # Process the main loop with AVX
    .Lmain_loop:
    vmovupd   (%r12), %ymm1
    vmulpd    %ymm0, %ymm1, %ymm1
    vmovupd   (%r13), %ymm2
    vaddpd    %ymm1, %ymm2, %ymm2
    vmovupd   %ymm2, (%r13)
    add     $32, %r12
    add     $32, %r13
    sub     $4, %r14
    jne     .Lmain_loop
    
    # Handle remaining elements (r15 = 0, 1, 2, or 3)
    # r15 contains the remaining count
    # r12 and r13 now point to the remaining elements
    
    test    %r15, %r15
    je      .Ldone
    
    # Process remaining 1-3 elements using SSE2 or scalar
    # We'll use a loop or direct handling
    
    # Let's use a simple loop for the remaining
    .Lremaining:
    movsd     (%r12), %xmm1
    mulsd     %xmm0, %xmm1
    movsd     (%r13), %xmm2
    addsd     %xmm1, %xmm2
    movsd     %xmm2, (%r13)
    add     $8, %r12
    add     $8, %r13
    sub     $1, %r15
    jne     .Lremaining
    
    .Ldone:
    # Restore registers
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    
    # Handle small n (< 4) case
    .Lsmall:
    test    %rbx, %rbx
    je      .Lsmall_done
    
    # Use SSE2 for small n
    .Lsmall_loop:
    movsd     (%r12), %xmm1
    mulsd     %xmm0, %xmm1
    movsd     (%r13), %xmm2
    addsd     %xmm1, %xmm2
    movsd     %xmm2, (%r13)
    add     $8, %r12
    add     $8, %r13
    sub     $1, %rbx
    jne     .Lsmall_loop
    
    .Lsmall_done:
    # Restore registers
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    
    .size axpy, .-axpy
    .section .note.GNU-stack, "", @progbits
