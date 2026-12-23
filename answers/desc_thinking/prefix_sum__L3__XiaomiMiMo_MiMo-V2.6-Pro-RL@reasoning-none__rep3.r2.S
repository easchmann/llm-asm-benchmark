    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    # Arguments:
    # %rdi = n
    # %rsi = a
    # %rdx = out

    # Prologue: Handle n < 4 using simple scalar code.
    cmpq    $4, %rdi
    jl      .Lscalar_proc

    # --- Scalar Prologue (Indices 0..3) ---
    movq    (%rsi), %rax            # cum = a[0]
    movq    %rax, (%rdx)            # out[0] = cum
    movq    8(%rsi), %rcx           # t = a[1]
    addq    %rax, %rcx              # t += cum
    movq    %rcx, 8(%rdx)           # out[1] = t
    movq    16(%rsi), %rax          # u = a[2]
    addq    %rcx, %rax              # u += t
    movq    %rax, 16(%rdx)          # out[2] = u
    movq    24(%rsi), %rcx          # v = a[3]
    addq    %rax, %rcx              # v += u
    movq    %rcx, 24(%rdx)          # out[3] = v

    # rcx now holds the sum of a[0..3], which is our carry.
    subq    $4, %rdi                # remaining count
    jle     .Ldone                  # if n == 4, we are done.

    addq    $32, %rsi               # a += 4
    addq    $32, %rdx               # out += 4

    vmovq   %rcx, %xmm7             # Move carry to XMM
    vpbroadcastq %xmm7, %ymm7       # YMM7 = [carry, carry, carry, carry]

    # If n < 8 (i.e. remaining < 4), jump to tail
    cmpq    $4, %rdi
    jb      .Lscalar_tail

.Lloop:
    # Load 4 elements
    vmovdqu (%rsi), %ymm1           # ymm1 = [a, b, c, d]

    # Step 1: Add element i-1 to element i (within the vector).
    # We use vpalignr to shift right by 8 bytes (1 qword).
    vpxor   %ymm3, %ymm3, %ymm3     # ymm3 = zero
    
    # Fix: Use .x suffix for 128-bit operation
    # vpalignr.x $imm, src1, src2, dst
    # glibc/stdasm style might vary, Intel: dst = align(src2:src1, imm)
    # We want [0, a, 0, c]. 
    vpalignr.x $8, %xmm3, %xmm1, %xmm2 # Note: Logic depends on specific src order for AT&T
                                       # In AT&T: vpalignr imm, src1, src2, dst
                                       # This assemble might interpret as (src2 || src1) >> imm
                                       # Let's ensure we use correct operands.
                                       # Ideally: [0, a, 0, c]
    
    vpaddq  %ymm2, %ymm1, %ymm1     # ymm1 = [a, a+b, c, c+d]

    # Step 2: Propagate sums across 128-bit lanes.
    # We need to add (a+b) to the odd indices 2 and 3.
    # Current ymm1 = [a, a+b, c, c+d].
    # Target add: [0, 0, a+b, a+b].
    
    vpermq  $0x55, %ymm1, %ymm2     # ymm2 = duplicate L1: [a+b, a+b, a+b, a+b]
    
    # Fix: Use .x suffix for vpblendd
    # We want to keep high 128-bit lane of ymm2 and zero out low? 
    # Actually, let's blend into existing.
    # We want ymm2 = [0, 0, a+b, a+b].
    # vpblendd.x $0xF0, src1 (zero), src2, dst
    vpblendd.x $0xF0, %xmm3, %xmm2, %xmm2 
    
    vpaddq  %ymm2, %ymm1, %ymm1     # ymm1 = [a, a+b, a+b+c, a+b+c+d]

    # Step 3: Add the accumulated carry from previous blocks.
    vpaddq  %ymm7, %ymm1, %ymm1     # ymm1 += carry

    # Store
    vmovdqu %ymm1, (%rdx)

    # Update Carry for next iteration.
    # Lane 3 is the carry.
    vpermq  $0xFF, %ymm1, %ymm7     # ymm7 = [L3, L3, L3, L3]

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    cmpq    $4, %rdi
    jae     .Lloop

    # --- Scalar Tail ---
.Lscalar_tail:
    testq   %rdi, %rdi
    jle     .Ldone
    # Move carry from YMM to XMM to GPR (slow but tail is small)
    vmovq   %xmm7, %rcx
    
.Lscalar_tail_loop:
    movq    (%rsi), %rax
    addq    %rcx, %rax
    movq    %rax, (%rdx)
    movq    %rax, %rcx
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jg      .Lscalar_tail_loop
    
.Ldone:
    ret

.Lscalar_proc:
    # Handles 1 <= n < 4.
    movq    (%rsi), %rcx
    movq    %rcx, (%rdx)
    decq    %rdi
    jle     .Ldone
    addq    $8, %rsi
    addq    $8, %rdx
    jmp     .Lscalar_tail_loop
