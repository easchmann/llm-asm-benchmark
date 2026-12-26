    .text
    .globl scal
    .type scal, @function
scal:
    # Arguments:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (double *)

    # Broadcast 'a' to all lanes of ymm1
    vbroadcastsd ymm1, xmm0

    # Calculate the number of bytes to process: n * 8
    # We use this to determine the vector loop count and loop back
    leaq (%rdi,%rdi,2), %rcx  # rcx = n * 3
    shlq $3, %rdi             # rdi = n * 8
    imulq $8, %rdi, %rcx      # This is wrong logic, let's just do standard math
    movq %rdi, %rcx           # rcx = n * 8 (total bytes/end offset)
    
    # Reset rdi to n for scalar tail logic
    # Actually, simpler: use rdx = total bytes = n * 8
    leaq 0(%rdi, %rdi, 2), %rdx  # rdx = n * 3
    shlq $3, %rdx                # rdx = n * 24 (oops, too much)
    
    # Recalculate properly
    # total_bytes = n * 8
    movq %rdi, %rdx
    shlq $3, %rdx         # rdx = n * 8

    # Check if n < 4, jump to vector loop check
    # We can process 4 doubles (32 bytes) at a time.
    cmpq $32, %rdx
    jb .Lvec_done

    # Vector Loop
    xorq %rcx, %rcx       # i = 0 (byte offset)
    # Main vector loop runs while rcx < (rdx - 32) [allowing overlap]
    # Or just standard: while (rcx < rdx) { load 4; rcx += 32 }
    
    # Let's align the loop simply:
    # We will process while there are at least 32 bytes remaining.
    
.Lvloop:
    # Pointer calculation: x + i
    # load 4 doubles
    vmulpd ymm0, ymm1, (%rsi,%rcx)
    
    # Store 4 doubles
    vmovupd %ymm0, (%rsi,%rcx)
    
    # Increment offset
    addq $32, %rcx
    
    # Check bounds
    # If rdx - rcx > 32, loop
    movq %rdx, %rax
    subq %rcx, %rax
    cmpq $32, %rax
    jae .Lvloop
    
    # Handle tail
    # rcx is current offset. rdx is total length.
    # We need to process rdx - rcx bytes.
    
.Lvec_done:
    # Test if we are at the end
    cmpq %rcx, %rdx
    je .Ldone
    
    # We have 1, 2, 3, or 7, etc elements left?
    # Since we subtracted 32, if we entered the loop, we might have up to 31 bytes left (up to 3 doubles).
    # Wait, if n=5, rdx=40. Loop runs once (32). i=32. rdx-i = 8 (1 double).
    # Scalar tail handles remainders exactly.
    
    # Scalar Tail Loop
.Ltail:
    cmpq %rcx, %rdx
    je .Ldone
    vmovsd (%rsi,%rcx), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rsi,%rcx)
    addq $8, %rcx
    jmp .Ltail

.Ldone:
    # Clear upper ymm state to be safe/good citizenship (AVX transition penalties)
    vzeroupper
    ret

    .size scal, .-scal
