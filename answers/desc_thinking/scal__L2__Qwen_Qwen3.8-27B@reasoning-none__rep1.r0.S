    .text
    .globl scal
    .type scal, @function
scal:
    # System V x86-64 calling convention:
    # rdi = n (long)
    # rsi = a (double)
    # rdx = x (double *)
    
    # Save a (the scalar) in a register. Since it's passed in xmm0? 
    # Wait, the C function signature is: void scal(long n, double a, double *x)
    # In System V ABI:
    #   rdi = n
    #   a (double) is passed in xmm0
    #   rdx = x
    #
    # So:
    # rdi = n
    # xmm0 = a
    # rdx = x
    
    mov     rax, rdi      # rax = n
    test    rax, rax
    je      .Ldone        # if n == 0, return (though problem says n >= 1)
    
    # We'll process elements. Let's use a loop.
    # a is in xmm0.
    # x is in rdx.
    # n is in rax.
    
    # We can do this with a simple loop, or use vectorization.
    # Since we can use AVX/AVX2, let's try to vectorize.
    # Each double is 8 bytes. AVX2 can process 2 doubles per instruction (ymm is 256 bits = 2 doubles).
    # Actually, ymm is 256 bits, so 256/64 = 4 doubles per ymm register.
    # Wait, no: ymm is 256 bits. 256/64 = 4. So 4 doubles per ymm.
    # Let me double-check: 
    #   xmm = 128 bits = 2 doubles
    #   ymm = 256 bits = 4 doubles
    #   zmm = 512 bits = 8 doubles (AVX-512, not allowed)
    
    # So with AVX2, we can process 4 doubles at a time.
    
    # Let's set up:
    # rdx = pointer to x
    # rax = n
    # xmm0 = a (we need to broadcast it to ymm)
    
    # Broadcast a from xmm0 to ymm0
    # vmovddup or vbroadcastsd
    # We can use: vbroadcastsd xmm0, ymm0
    # But we need to be careful: xmm0 has a, we want to load it into ymm0 as broadcast.
    
    # Let's save the pointer and count.
    
    # Process 4-at-a-time with AVX2:
    
    # First, handle the tail (n mod 4) at the end, or do it at the beginning.
    # Easier: process full chunks of 4, then handle remainder.
    
    # Let's compute how many groups of 4 we can process.
    
    # rax = n
    # rdx = x
    
    # Save a to memory? No, we can broadcast it.
    
    # Broadcast a to ymm0
    # Actually, let's just do it element by element for simplicity, or use AVX for the bulk.
    
    # Let's use AVX2 for the bulk:
    
    # r8 = n (we'll use it as counter)
    # rdx = x
    # ymm0 = broadcast of a
    
    # But we need to be careful about alignment. The problem doesn't say x is aligned.
    # We can use unaligned loads/stores.
    
    # Let's do:
    
    # rax = n
    # rdx = x
    # xmm0 = a
    
    # Move a to a local variable for broadcast
    # We'll use ymm0 for the broadcast of a.
    
    # Let's restructure:
    
    # rdi = n -> move to rax
    # xmm0 = a
    # rdx = x
    
    # Broadcast a to ymm0
    # vbroadcastsd ymm0, xmm0  # this is valid syntax? In AT&T, it's: vbroadcastsd xmm0, ymm0
    
    # Actually, in AT&T syntax: dst, src
    # vbroadcastsd xmm0, ymm0  means ymm0 = broadcast(xmm0[0])
    
    # Let's proceed:
    
    mov     rax, rdi
    mov     rcx, rdx      # rcx = x
    # xmm0 = a
    vbroadcastsd  xmm0, ymm0   # ymm0 = {a, a, a, a}
    
    # Now loop:
    # We'll process 4 doubles at a time while n >= 4
    # Then handle the remainder (0-3) element by element.
    
    # Let's use rax as counter
    # rcx as pointer
    
.Lloop4:
    cmp     rax, 4
    jl      .Lend4        # if rax < 4, go to remainder
    
    vmovupd ymm1, (rcx)   # load 4 doubles
    vmulpd  ymm1, ymm0    # multiply by a
    vmovupd (rcx), ymm1   # store back
    
    add     rcx, 32       # 4 * 8 = 32 bytes
    sub     rax, 4
    jmp     .Lloop4

.Lend4:
    # Now handle rax remaining elements (0, 1, 2, or 3)
    # Use scalar operations
    
    # If rax == 0, done
    # If rax >= 1:
    cmp     rax, 1
    jb      .Ldone
    
    # Process 1 element
    movsd   xmm1, (rcx)
    mulsd   xmm1, xmm0
    movsd   (rcx), xmm1
    add     rcx, 8
    sub     rax, 1
    
    # If rax >= 1:
    cmp     rax, 1
    jb      .Ldone
    
    # Process 1 element
    movsd   xmm1, (rcx)
    mulsd   xmm1, xmm0
    movsd   (rcx), xmm1
    add     rcx, 8
    sub     rax, 1
    
    # If rax >= 1:
    cmp     rax, 1
    jb      .Ldone
    
    # Process 1 element
    movsd   xmm1, (rcx)
    mulsd   xmm1, xmm0
    movsd   (rcx), xmm1
    add     rcx, 8
    sub     rax, 1

.Ldone:
    ret
    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
