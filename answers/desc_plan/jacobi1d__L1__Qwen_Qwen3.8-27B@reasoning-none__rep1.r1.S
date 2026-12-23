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
    # Syntax: vbroadcastsd xmm/m64, ymm
    vbroadcastsd  ymm7, .LC0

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
    movq    %r8, %r9        # r9 = number of elements
    shrq    $2, %r9         # r9 = vec_count = (n-2) / 4
    movq    %r8, %r11       # Save original count to calculate remainder later if needed, 
                            # but simpler: rem = r8 - r9*4
    imulq   $4, %r9, %r10   # r10 = vec_count * 4
    subq    %r10, %r8, %r11 # r11 = rem = (n-2) % 4

    # We need vec_count in a register for the loop. Let's use r10 for vec_count and r11 for rem.
    # Wait, I overwrote r8? No, r8 is n-2. 
    # Let's restart the calculation cleanly to avoid confusion.
    movq    %r8, %r9        # r9 = n-2
    shrq    $2, %r9         # r9 = vec_count
    movq    %r8, %r11       # r11 = n-2
    andq    $3, %r11        # r11 = rem
    # r9 is vec_count, r11 is rem.
    # We need r10 as loop counter for vec_count.
    movq    %r9, %r10       # r10 = loop counter for vector loop

    # Initialize pointers
    # Vector load base A starts at index 0 (since first B is index 1, needs A[0], A[1], A[2])
    # Vector store base B starts at index 1
    leaq    (%r13), %rax    # rax = A + 0
    leaq    8(%r14), %rbx   # rbx = B + 8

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
    # Syntax: vaddpd src1, src2, dst
    vaddpd  ymm1, ymm0, ymm0  # ymm0 = ymm0 + ymm1
    vaddpd  ymm2, ymm0, ymm0  # ymm0 = ymm0 + ymm2

    # Multiply by 1/3
    vmulpd  ymm7, ymm0, ymm0  # ymm0 = ymm0 * ymm7

    # Store to B
    vmovupd ymm0, (%rbx)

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
    addsd   (%rax), xmm0    # xmm0 = xmm0 + A[i]
    addsd   8(%rax), xmm0   # xmm0 = xmm0 + A[i+1]
    mulsd   ymm7, xmm0      # Note: mulsd takes xmm/m64, xmm. ymm7 is the source.
                            # Wait, AVX allows mixing ymm/xmm? 
                            # mulsd xmm0, ymm7? 
                            # In AT&T syntax: mulsd src, dst.
                            # If src is ymm7 (256-bit) and dst is xmm0 (128-bit), this might be invalid.
                            # Let's load the scalar constant into a specific xmm or just use the lower part.
                            # vbroadcastsd put the value in all 4 lanes.
                            # We can use vmovsd to extract or just use the value in a scalar register.
                            # Better: load the constant into xmm7? No, we used ymm7.
                            # Let's just load the double from memory again or move from ymm7.
                            # Actually, `mulsd` accepts an xmm source or mem.
                            # If we use ymm7 as source, it's a 256-bit register. The instruction `mulsd` only looks at the low 64 bits.
                            # However, the assembler might complain about size mismatch if it sees ymm7.
                            # Let's use `vmovsd xmm1, ymm7`? No, that's not right either.
                            # Simplest: load the constant into a scalar xmm register at the start if needed, 
                            # or just use the value from memory .LC0.
                            # But we are in a loop. Loading from memory is fine.
                            # Or, we can just use the fact that xmm0 holds the result.
                            # Let's use `mulsd .LC0, xmm0`? That reloads the constant.
                            # Or, we can broadcast to ymm7, and for scalar, just use the low bits.
                            # In AVX, you can use `vmulsd xmm0, ymm7`? No, `vmulsd` is `vmulsd src1, src2, dst`.
                            # `vmulsd xmm0, ymm7` is invalid syntax for 2-instruction form?
                            # Standard 3-op: `vmulsd xmm1, ymm7, xmm0`? 
                            # The source must be same width as dest? 
                            # `vmulsd` operates on 64-bit lanes.
                            # If I use ymm7, I should probably use a 256-bit destination or ensure the assembler handles it.
                            # Let's stick to SSE2 for scalar part to be safe and simple.
                            # Load constant into xmm1 once?
                            # Let's reload from memory to be safe and clean.
                            mulsd   .LC0, xmm0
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
    # r8 still holds n-2
    movq    %r8, %r9
    shrq    $2, %r9         # r9 = vec_count
    andq    $3, %r8, %r11   # Wait, r8 is n-2. andq $3, r8 modifies r8. 
                            # We need to preserve r8 for next outer loop?
                            # No, we recompute r8 at the start of outer loop? 
                            # No, r8 is calculated once before outer loop.
                            # We modified r8 in pass1? 
                            # In pass1: 
                            # movq %r8, %r11
                            # andq $3, %r11
                            # So r8 is preserved. Good.
    
    movq    %r9, %r10       # r10 = vec_count for loop

    # Initialize pointers
    # Source B, Dest A
    leaq    (%r14), %rax    # rax = B + 0
    leaq    8(%r13), %rbx   # rbx = A + 8

    testq   %r10, %r10
    je      scalar_tail_2

vec_loop_2:
    vmovupd ymm0, (%rax)
    vmovupd ymm1, 8(%rax)
    vmovupd ymm2, 16(%rax)

    vaddpd  ymm1, ymm0, ymm0
    vaddpd  ymm2, ymm0, ymm0

    vmulpd  ymm7, ymm0, ymm0

    vmovupd ymm0, (%rbx)

    addq    $32, %rax
    addq    $32, %rbx

    decq    %r10
    jg      vec_loop_2

    testq   %r11, %r11
    je      end_iteration

scalar_tail_2:
    movsd   xmm0, -8(%rax)
    addsd   (%rax), xmm0
    addsd   8(%rax), xmm0
    mulsd   .LC0, xmm0
    movsd   xmm0, (%rbx)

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
