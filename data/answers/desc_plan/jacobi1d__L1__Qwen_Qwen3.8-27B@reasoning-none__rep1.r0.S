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
    vbroadcastsd  ymm7, .LC0

    # Precompute (n - 2) * 8 bytes for total inner length in bytes
    # %r8 will hold the number of elements to update (n-2)
    leaq    -2(%r12), %r8   # r8 = n - 2

    # If tsteps is 0, we skip everything, but tsteps >= 1 per spec.
    # We still check to be safe or just run the loop.
    # Outer loop counter is r15.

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
    movq    %r8, %r9        # r9 = number of elements
    xorq    %r10, %r10      # r10 = vector count
    xorq    %r11, %r11      # r11 = remainder
    shrq    $2, %r9         # r9 = vec_count = (n-2) / 4
    andq    $3, %r11        # r11 = rem = (n-2) % 4
    movq    %r9, %r10       # r10 = vec_count (save for loop)

    # Initialize pointers
    # Vector load base A starts at index 0 (since first B is index 1, needs A[0], A[1], A[2])
    # Vector store base B starts at index 1
    leaq    0(%r13), %rax   # rax = A + 0
    leaq    8(%r14), %rbx   # rbx = B + 8

    # Vector Loop
    testq   %r10, %r10
    je      scalar_tail_1

vec_loop_1:
    # Load 3 overlapping vectors from A
    # v0: A[j-1 ... j+2]  -> [rax]
    # v1: A[j ... j+3]    -> [rax+8]
    # v2: A[j+1 ... j+4]  -> [rax+16]
    vmovupd ymm0, 0(%rax)
    vmovupd ymm1, 8(%rax)
    vmovupd ymm2, 16(%rax)

    # Sum
    vaddpd  ymm0, ymm1, ymm0
    vaddpd  ymm0, ymm2, ymm0

    # Multiply by 1/3
    vmulpd  ymm0, ymm7, ymm0

    # Store to B
    vmovupd 0(%rbx), ymm0

    # Advance pointers by 32 bytes (4 doubles)
    addq    $32, %rax
    addq    $32, %rbx

    decq    %r10
    jg      vec_loop_1

    # Scalar Tail
    testq   %r11, %r11
    je      pass2_setup

scalar_tail_1:
    # r11 is the count
    # rax, rbx are currently at the correct positions
    # Current index i corresponds to rax - A_base / 8
    # A[i-1] is at rax - 8
    # A[i]   is at rax
    # A[i+1] is at rax + 8
    # B[i]   is at rbx

    movsd   xmm0, -8(%rax)  # A[i-1]
    addsd   xmm0, (%rax)    # + A[i]
    addsd   xmm0, 8(%rax)   # + A[i+1]
    mulsd   xmm0, ymm7      # * 1/3
    movsd   (%rbx), xmm0    # B[i] = ...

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
    # Recalculate loop parameters (r8 is still n-2)
    movq    %r8, %r9
    shrq    $2, %r9         # r9 = vec_count
    andq    $3, %r11        # r11 = rem (reuse r11 for rem count, r9 for vec count)
    movq    %r9, %r10       # r10 = vec_count

    # Initialize pointers
    # Source B, Dest A
    leaq    0(%r14), %rax   # rax = B + 0
    leaq    8(%r13), %rbx   # rbx = A + 8

    testq   %r10, %r10
    je      scalar_tail_2

vec_loop_2:
    vmovupd ymm0, 0(%rax)
    vmovupd ymm1, 8(%rax)
    vmovupd ymm2, 16(%rax)

    vaddpd  ymm0, ymm1, ymm0
    vaddpd  ymm0, ymm2, ymm0

    vmulpd  ymm0, ymm7, ymm0

    vmovupd 0(%rbx), ymm0

    addq    $32, %rax
    addq    $32, %rbx

    decq    %r10
    jg      vec_loop_2

    testq   %r11, %r11
    je      end_iteration

scalar_tail_2:
    movsd   xmm0, -8(%rax)
    addsd   xmm0, (%rax)
    addsd   xmm0, 8(%rax)
    mulsd   xmm0, ymm7
    movsd   (%rbx), xmm0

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
