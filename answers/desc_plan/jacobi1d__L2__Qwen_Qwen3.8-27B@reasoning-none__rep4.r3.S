    .globl jacobi1d
    .type jacobi1d, @function

    .section .rodata
    .align 8
.Lconst_1_3:
    .quad 0x3FE5555555555555

    .text
jacobi1d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments (System V x86-64):
    # rdi = tsteps, rsi = n, rdx = A, rcx = B

    # Save tsteps in rbx (callee-saved)
    movq    %rdi, %rbx

    # Save base pointers
    movq    %rdx, %r12      # r12 = A base
    movq    %rcx, %r13      # r13 = B base

    # m = n - 2 (number of interior elements)
    leaq    -2(%rsi), %r15  # r15 = m = n - 2

    # k = m / 4 (number of full vector iterations)
    movq    %r15, %r14
    sarq    $2, %r14        # r14 = k

    # rem = m % 4
    movq    %r15, %r11
    andq    $3, %r11        # r11 = rem (using r11 as scratch, not callee-saved)

    # Check if tsteps == 0
    cmpq    $0, %rbx
    je      .Ldone

    # Load 1/3.0 constant into ymm4
    movsd   .Lconst_1_3(%rip), %xmm4
    vbroadcastsd %xmm4, %ymm4

.Louter:
    # Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1..n-2
    # Vector part: k iterations
    # For the vector part, we process 4 elements at a time.
    # The source pointers need to be set up so that:
    #   - We read A[i-1], A[i], A[i+1] for i in [1, 4]
    #   - This means reading from A[0..3], A[1..4], A[2..5]
    #   - So the base pointer for A should start at A[0]
    #   - The destination pointer for B should start at B[1]
    leaq    0(%r12), %rax   # rax = A base (source)
    leaq    8(%r13), %rcx   # rcx = B + 8 (destination, starting at B[1])
    movq    %r14, %rdi      # rdi = k (loop counter)

.Lvec_p1:
    testq   %rdi, %rdi
    je      .Lscalar_p1
    # Load three consecutive YMM registers from A
    vmovupd %ymm0, 0(%rax)     # A[i-1..i+2] for i=1: A[0..3]
    vmovupd %ymm1, 8(%rax)     # A[i..i+3] for i=1: A[1..4]
    vmovupd %ymm2, 16(%rax)    # A[i+1..i+4] for i=1: A[2..5]
    # Compute sum = A[i-1] + A[i] + A[i+1]
    vaddpd  %ymm1, %ymm0, %ymm3   # ymm3 = A[i-1] + A[i]
    vaddpd  %ymm2, %ymm3, %ymm0   # ymm0 = (A[i-1] + A[i]) + A[i+1]
    # Multiply by 1/3
    vmulpd  %ymm4, %ymm0, %ymm0
    # Store to B[i..i+3]
    vmovupd %ymm0, 0(%rcx)
    # Advance pointers
    addq    $32, %rax
    addq    $32, %rcx
    decq    %rdi
    jnz     .Lvec_p1

.Lscalar_p1:
    # Scalar tail for Phase 1: process rem elements
    # After the vector loop, rax points to A[4*k], rcx points to B[1+4*k]
    # But we need to handle the remaining rem elements correctly.
    # The vector loop processed elements 1..4*k.
    # The scalar tail should process elements 4*k+1 .. 4*k+rem
    # However, the pointer rax has been advanced by 32*k bytes = 4*k*8 bytes
    # So rax now points to A[4*k], and rcx points to B[1+4*k]
    # For the scalar tail, we need to compute B[i] for i = 4*k+1 .. 4*k+rem
    # But wait: the vector loop condition was "if k > 0", and it processes k iterations.
    # After k iterations, rax = A + 32*k = A + 8*(4*k), so rax points to A[4*k]
    # rcx = B + 8 + 32*k = B + 8*(4*k+1), so rcx points to B[4*k+1]
    # Now we need to process rem elements: i = 4*k+1 to 4*k+rem
    # But these are the same indices we're about to compute!
    # Wait, I think I'm confusing myself. Let me re-think.
    
    # Actually, the vector loop processes k chunks of 4 elements each.
    # Chunk j (0-indexed) processes i = 4*j+1 to 4*j+4.
    # After all k chunks, we've processed i = 1 to 4*k.
    # The remaining elements are i = 4*k+1 to 4*k+rem.
    # But rem = m % 4, and m = n-2, so 4*k + rem = m, meaning 4*k + rem = n-2.
    # So the remaining indices are 4*k+1 to n-2, which is exactly rem elements.
    
    # However, I realize there's a subtle issue. The vector loop advances rax and rcx by 32 bytes each iteration.
    # After k iterations, rax = A + 32k and rcx = B + 8 + 32k.
    # For the scalar tail, we need to start at the correct position.
    # Let me re-initialize the pointers for the scalar tail.
    
    # Actually, looking at the code again, I see that after the vector loop, 
    # rax and rcx have already been advanced. But I think the logic is:
    # - If k > 0, the vector loop runs k times, advancing rax and rcx.
    # - Then the scalar tail processes the remaining rem elements starting from the new positions.
    
    # But wait, I think I made an error. Let me re-examine.
    
    # For k full vector iterations:
    # Iteration 0: processes i=1,2,3,4. Reads A[0..3], A[1..4], A[2..5]. Writes B[1..4].
    #             rax advances to A+32, rcx advances to B+40 (B+8+32)
    # Iteration 1: processes i=5,6,7,8. Reads A[4..7], A[5..8], A[6..9]. Writes B[5..8].
    #             rax advances to A+64, rcx advances to B+72
    
    # After k iterations, we've processed i=1 to 4k.
    # rax = A + 32k, rcx = B + 8 + 32k
    
    # Now for the scalar tail, we need to process i=4k+1 to 4k+rem.
    # The next element to process is i=4k+1.
    # For i=4k+1:
    #   Read A[4k], A[4k+1], A[4k+2]
    #   Write B[4k+1]
    # Current rax = A + 32k = A + 8*(4k), so rax points to A[4k]
    # Current rcx = B + 8 + 32k = B + 8*(4k+1), so rcx points to B[4k+1]
    # So the pointers are correctly positioned for the scalar tail!
    
    # Now process rem scalar elements
    movq    %r11, %rdi      # rdi = rem
    testq   %rdi, %rdi
    je      .Lphase2

.Lscalar_p1_loop:
    # Read A[i-1], A[i], A[i+1]
    vmovsd  0(%rax), %xmm0      # A[i-1]
    vmovsd  8(%rax), %xmm1      # A[i]
    vmovsd  16(%rax), %xmm2     # A[i+1]
    # Compute (A[i-1] + A[i] + A[i+1]) / 3
    vaddsd  %xmm1, %xmm0, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    # Write to B[i]
    vmovsd  %xmm0, 0(%rcx)
    # Advance pointers
    addq    $8, %rax
    addq    $8, %rcx
    decq    %rdi
    jnz     .Lscalar_p1_loop

.Lphase2:
    # Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1..n-2
    # Vector part: k iterations
    # Similar to Phase 1, but swap A and B roles.
    # Source is B, destination is A.
    # For the vector part:
    #   - We read B[i-1], B[i], B[i+1] for i in [1, 4]
    #   - This means reading from B[0..3], B[1..4], B[2..5]
    #   - So the base pointer for B should start at B[0]
    #   - The destination pointer for A should start at A[1]
    leaq    0(%r13), %rax   # rax = B base (source)
    leaq    8(%r12), %rcx   # rcx = A + 8 (destination, starting at A[1])
    movq    %r14, %rdi      # rdi = k

.Lvec_p2:
    testq   %rdi, %rdi
    je      .Lscalar_p2
    vmovupd %ymm0, 0(%rax)     # B[i-1..i+2]
    vmovupd %ymm1, 8(%rax)     # B[i..i+3]
    vmovupd %ymm2, 16(%rax)    # B[i+1..i+4]
    vaddpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, 0(%rcx)
    addq    $32, %rax
    addq    $32, %rcx
    decq    %rdi
    jnz     .Lvec_p2

.Lscalar_p2:
    # Scalar tail for Phase 2
    # After the vector loop, rax points to B[4*k], rcx points to A[4*k+1]
    movq    %r11, %rdi      # rdi = rem
    testq   %rdi, %rdi
    je      .Louter_end

.Lscalar_p2_loop:
    vmovsd  0(%rax), %xmm0      # B[i-1]
    vmovsd  8(%rax), %xmm1      # B[i]
    vmovsd  16(%rax), %xmm2     # B[i+1]
    vaddsd  %xmm1, %xmm0, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%rcx)
    addq    $8, %rax
    addq    $8, %rcx
    decq    %rdi
    jnz     .Lscalar_p2_loop

.Louter_end:
    decq    %rbx
    jnz     .Louter

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size jacobi1d, .-jacobi1d
