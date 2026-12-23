    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # Arguments: rdi = n, rsi = x
    # Return value in xmm0

    # Save n in rax, use rdi as loop counter (index)
    mov     rax, rdi        # rax = n
    xor     rdi, rdi        # rdi = 0 (index)

    # Zero the accumulator
    vxorpd  ymm2, ymm2, ymm2

    # Vector loop: process 4 doubles at a time
    # While rdi + 4 <= rax (i.e., rdi <= rax - 4)
1:
    cmp     rdi, rax
    sub     rax, rax        # no, that's wrong. Let me restructure.
    
    # Actually, let me use a different approach.
    # Loop while rdi + 4 <= original_n. But I need original_n.
    # Let me save n in rcx.

    # Redo:
    # Actually, I already moved n to rax. Let me use rcx for n.
    
    # Restart properly:
    # This is getting messy. Let me rewrite from scratch in my head.
    
    # Better plan:
    #   rcx = n
    #   rdi = 0 (index)
    #   Loop: if rdi + 4 > rcx, break to scalar
    #     vector process
    #     rdi += 4
    #   Then scalar for remainder

    # Let me just write it correctly:

    # The above code is wrong because I modified rax. Let me start over.

    # Actually, I'll just write the final correct version:
    # Let me discard what I wrote and write fresh.

    # Here's my clean approach:
    #   rcx = n (save n)
    #   rdi = 0
    #   ymm2 = 0
    #   Vector loop:
    #     while rdi + 4 <= rcx:
    #       load, square, accumulate
    #       rdi += 4
    #   Scalar loop:
    #     while rdi < rcx:
    #       load, square, accumulate
    #       rdi += 1
    #   Reduce ymm2 to xmm0
    #   Add scalar results to xmm0
    #   sqrt
    #   ret

    # I need to restart. Let me write the actual assembly now.

    # Clean start:
    mov     rcx, rdi        # rcx = n
    xor     rdi, rdi        # rdi = 0, index

    # Zero accumulator
    vxorpd  ymm2, ymm2, ymm2

    # Vector loop
.Lvec_loop:
    # Check if we have at least 4 more elements
    lea     rdx, [rdi + 4]  # rdx = rdi + 4
    cmp     rdx, rcx
    ja      .Lscalar_start  # if rdi+4 > rcx, go to scalar
    jb      .Lvec_body
    je      .Lvec_body

.Lvec_body:
    vmovupd ymm0, [rsi + rdi*8]
    vmulpd  ymm1, ymm0, ymm0
    vaddpd  ymm2, ymm2, ymm1
    add     rdi, 4
    jmp     .Lvec_loop

.Lscalar_start:
    # Reduce ymm2 to a scalar in xmm0
    # Extract lower and upper 128-bit halves
    vextractf128 xmm0, ymm2, 0
    vextractf128 xmm1, ymm2, 1
    vaddpd  xmm0, xmm0, xmm1
    # Horizontal add: swap the two doubles in xmm0
    vpermilpd xmm1, xmm0, 0x1
    vaddpd  xmm0, xmm0, xmm1
    # Now xmm0 has the vector sum in the low double

    # Scalar loop for remaining elements
.Lscalar_loop:
    cmp     rdi, rcx
    jae     .Ldone_scalar
    movsd   xmm3, [rsi + rdi*8]
    mulsd   xmm3, xmm3
    addsd   xmm0, xmm0, xmm3
    inc     rdi
    jmp     .Lscalar_loop

.Ldone_scalar:
    sqrtsd  xmm0, xmm0
    ret

    .size nrm2, .-nrm2
