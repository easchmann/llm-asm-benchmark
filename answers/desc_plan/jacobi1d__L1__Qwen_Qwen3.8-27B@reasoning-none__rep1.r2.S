    .text
    .globl jacobi1d
    .type jacobi1d, @function

    # 1.0 / 3.0 as 64-bit double
    .LC0:
    .quad 0x3FDE555555555555   # 0.3333333333333333

jacobi1d:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved registers
    # %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    movq    %rdi, %r15      # r15 = tsteps
    movq    %rsi, %r12      # r12 = n
    movq    %rdx, %r13      # r13 = A
    movq    %rcx, %r14      # r14 = B

    # Load constant 1/3.0 into ymm7 (broadcast to all 4 lanes)
    # Syntax: vbroadcastsd ymm, m64
    vbroadcastsd  ymm7, .LC0(%rip)

    # Precompute n - 2
    leaq    -2(%r12), %r8   # r8 = n - 2

outer_loop:
    testq   %r15, %r15
    jle     end_outer       # if tsteps <= 0, exit (spec says >=1, but safe)
    decq    %r15

    # ---------------------------------------------------------
    # Pass 1: Compute B from A
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    # Source: A (r13), Dest: B (r14)
    # ---------------------------------------------------------

    # Calculate vector count and remainder for n-2 elements
    # r9 = vec_count = (n-2) / 4
    # r11 = rem = (n-2) % 4
    movq    %r8, %r9
    shrq    $2, %r9
    movq    %r8, %r11
    andq    $3, %r11
    # r10 is the loop counter for vector iterations
    movq    %r9, %r10

    # Initialize pointers
    # Vector load base A starts at index 0 (byte offset 0)
    # Vector store base B starts at index 1 (byte offset 8)
    leaq    (%r13), %rax    # rax = A base
    leaq    8(%r14), %rbx   # rbx = B base + 8

    # Vector Loop
    testq   %r10, %r10
    je      scalar_tail_1

vec_loop_1:
    # Load 3 overlapping vectors from A
    # v0: A[j-1 ... j+2]  -> [rax]
    # v1: A[j ... j+3]    -> [rax+8]
    # v2: A[j+1 ... j+4]  -> [rax+16]
    vmovupd ymm0, (%rax)
    vmovupd ymm1, 8(%rax)
    vmovupd ymm2, 16(%rax)

    # Sum
    vaddpd  ymm0, ymm1, ymm0  # ymm0 = ymm0 + ymm1
    vaddpd  ymm0, ymm2, ymm0  # ymm0 = ymm0 + ymm2

    # Multiply by 1/3
    vmulpd  ymm0, ymm7, ymm0  # ymm0 = ymm0 * ymm7

    # Store to B
    vmovupd (%rbx), ymm0

    # Advance pointers by 32 bytes (4 doubles)
    addq    $32, %rax
    addq    $32, %rbx

    decq    %r10
    jg      vec_loop_1

    # Scalar Tail
    testq   %r11, %r11
    je      pass2_setup

scalar_tail_1:
    # r11 is the count of remaining elements
    # rax points to A[current_index]
    # rbx points to B[current_index]
    # We need to compute B[current_index] = (A[current-1] + A[current] + A[current+1]) / 3
    
    movsd   xmm0, -8(%rax)  # A[i-1]
    addsd   (%rax), xmm0    # xmm0 = A[i-1] + A[i]
    addsd   8(%rax), xmm0   # xmm0 = A[i-1] + A[i] + A[i+1]
    mulsd   .LC0(%rip), xmm0 # xmm0 = sum * (1/3)
    movsd   xmm0, (%rbx)    # B[i] = ...

    addq    $8, %rax
    addq    $8, %rbx
    decq    %r11
    jg      scalar_tail_1

    # ---------------------------------------------------------
    # Pass 2: Compute A from B
    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    # Source: B (r14), Dest: A (r13)
    # ---------------------------------------------------------

pass2_setup:
    # Recalculate loop parameters
    # r8 still holds n-2 (it was not modified in Pass 1 logic correctly? 
    # Let's check: In Pass 1, we did movq %r8, %r9 and movq %r8, %r11. 
    # We did NOT modify r8 directly. So r8 is still n-2. Good.
    
    movq    %r8, %r9
    shrq    $2, %r9         # r9 = vec_count
    movq    %r8, %r11
    andq    $3, %r11        # r11 = rem
    movq    %r9, %r10       # r10 = loop counter for vector loop

    # Initialize pointers
    # Source B, Dest A
    leaq    (%r14), %rax    # rax = B base
    leaq    8(%r13), %rbx   # rbx = A base + 8

    testq   %r10, %r10
    je      scalar_tail_2

vec_loop_2:
    vmovupd ymm0, (%rax)
    vmovupd ymm1, 8(%rax)
    vmovupd ymm2, 16(%rax)

    vaddpd  ymm0, ymm1, ymm0
    vaddpd  ymm0, ymm2, ymm0

    vmulpd  ymm0, ymm7, ymm0

    vmovupd (%rbx), ymm0

    addq    $32, %rax
    addq    $32, %rbx

    decq    %r10
    jg      vec_loop_2

    testq   %r11, %r11
    je      end_iteration

scalar_tail_2:
    movsd   xmm0, -8(%rax)  # B[i-1]
    addsd   (%rax), xmm0    # + B[i]
    addsd   8(%rax), xmm0   # + B[i+1]
    mulsd   .LC0(%rip), xmm0
    movsd   xmm0, (%rbx)    # A[i] = ...

    addq    $8, %rax
    addq    $8, %rbx
    decq    %r11
    jg      scalar_tail_2

end_iteration:
    jmp     outer_loop

end_outer:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
