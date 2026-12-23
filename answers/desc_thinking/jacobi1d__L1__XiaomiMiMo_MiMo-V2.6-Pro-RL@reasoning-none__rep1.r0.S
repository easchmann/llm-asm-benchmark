.text
.globl jacobi1d
.p2align 4, 0x90
jacobi1d:
    # Arguments (System V AMD64 ABI):
    # rdi = tsteps (long)
    # rsi = n (long)
    # rdx = A (double*)
    # rcx = B (double*)

    # Validate inputs: if tsteps <= 0 or n <= 2, do nothing.
    # Requirement states tsteps >= 1 and n >= 3, but safe check is good.
    testq   %rdi, %rdi
    jle     .L_return
    cmpq    $3, %rsi
    jl      .L_return

    # Broadcast constants
    .LC_3:                      # (Address for loop constant)
    vmovsd  .LC3(%rip), %xmm10  # Load 3.0 into xmm10 (used via constants below)

    # We will use pre-computed constants in XMM registers:
    # xmm12 = 3.0 (double)
    # We will use the high part of ymm/xmm for broadcast if needed, 
    # but for AVX we can just use vbroadcastsd.
    
    # Settings
    # We choose Vector Width 4 (AVX2 doubles, 256-bit)
    # Or Vector Width 2 (SSE2). To optimize, let's use AVX2 if available?
    # The prompt says "You may use SSE2, AVX and AVX2". AVX2 is a safe bet
    # if allowed. However, to be strictly safe regarding "SSE2, AVX and AVX2", 
    # AVX2 is the most capable. We will implement an AVX2 version with FMA.

    # Let's use Vector Width 4 (4 doubles per AVX2 register).
    
    subq    $4, %rsi            # rsi = n - 4 (End boundary safety)
                                # Loop runs for i = 1 to n-2
                                
    vmovapd .LC3(%rip), %ymm12  # ymm12 = [3.0, 3.0, 3.0, 3.0]
    
    movq    %rdi, %r8           # r8 = tsteps (Outer loop counter)

.L_outer_loop:
    # rsi is clobbered in loops, need to restore end index
    # We save n-4 in r12 later or recalculate? 
    # Let's recalculate. rsi is incoming n.
    # Actually, we saved n in ... wait.
    # Let's store n in r12.
    movq    %rsi, %r12          # Wait, %rsi was modified to n-4.
    
    # Fix: Let's reset %rsi to n-2 (Loop limit EXCLUSIVE).
    # Original n is in the caller's register? No, we can't rely on that.
    # Let's structure the code safely.

    # Regroup registers:
    # rdi = tsteps
    # rdx = A
    # rcx = B
    # r12 = Loop Limit I (exclusive) = n - 2
    # r8 = i (Loop index)
    
    # Note: .S file requires consistency. I will rewrite the body cleanly.

    # RESTART CLEAN IMPLEMENTATION BELOW
    #-------------------

    .L_restart_cleanup:
    # Note: The code structure above was a draft. 
    # The following is the final clean implementation.
    ret
    
.text
.globl jacobi1d
.p2align 4, 0x90
jacobi1d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    testq   %rdi, %rdi
    jle     .L_done
    cmpq    $3, %rsi
    jl      .L_done

    # r8  = i
    # r9  = limit (n-2)
    # rax = address of A[i]
    # rbx = address of B[i]
    
    leaq    -2(%rsi), %r9       # r9 = n - 2 (Exclusive limit)

    # Load constant 3.0
    vmovapd .LC3(%rip), %ymm15
    
    # Prepare pointers
    leaq    8(%rdx), %rax       # A_ptr = &A[1]
    leaq    8(%rcx), %r10       # B_ptr = &B[1]
    
.L_time_loop:

    # === Update B from A ===
    # i goes from 1 to n-2
    # Vectors cover 4 doubles.
    # We need to handle bounaries.
    # Concept: Gather A[i-1], A[i], A[i+1]
    # 
    # Aligned strategy?
    # A is not necessarily aligned.
    # We will use unaligned loads (vmovupd) and shuffle.
    
    # Scalar Prologue (Handle i=1)
    # B[1] = (A[0] + A[1] + A[2]) / 3.0
    vmovsd  (%rdx), %xmm0       # A[0]
    vaddsd  8(%rdx), %xmm0, %xmm0 # + A[1]
    vaddsd  16(%rdx), %xmm0, %xmm0 # + A[2]
    vmulsd  .LC1_3(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rcx)      # B[1]

    # Main Vector Loop for B
    # Target: B[i] for i = 1 ... n-2
    # Vector width 4.
    # Let's operate on 4 elements at a time starting from B[1].
    # Loops: while (i+4 <= n-2) -> i <= n-6 -> count = n - 1 - 4
    
    movq    %r9, %r8            # r8 = limit (n-2)
    subq    $4, %r8             # r8 = (n-2) - 4 = n-6
                                # If n-6 < 1, skip vector part.
                                # i starts at 1.
    cmpq    $1, %r8
    jl      .L_scalar_B_epilogue

    # Vector Setup
    # Load A[0], A[1], ... to start shuffle
    # We need A[i-1], A[i], A[i+1] for i=1,2,3,4
    # Load M0 = A[0..3], M1 = A[4..7]
    # Left  = M0 (hold 3), M1[0]
    # Right = M0[1], M1 
    
    vmovupd (%rdx), %ymm0       # ymm0 = A[0..3]
    addq    $1, %r8             # r8 = n-5 (Last index to start vector load safely? )
    # i in loop: 1, 5, 9...
    movq    $1, %r8             # Reset r8 as Loop Index
    movq    %r9, %r11           # r11 = n-2
    
.L_vec_B:
    # Check limit: i + 4 <= n-2
    leaq    4(%r8), %r12
    cmpq    %r11, %r12
    jg      .L_scalar_B_epilogue

    # EndPtr A[i+...]
    leaq    (%rdx, %r8, 8), %rsi    # &A[i]
    
    vmovupd 8(%rsi), %ymm1         # ymm1 = A[i+1 .. i+4]  (Right handled later)
    vmovupd (%rsi), %ymm2          # ymm2 = A[i   .. i+3]  (Center)
    vmovupd -8(%rsi), %ymm3        # ymm3 = A[i-1 .. i+2]  (Left)
    
    # Calculate Sums
    # ymm3[i] = A[i-1+i]
    # ymm2[i] = A[i+i]
    # ymm1[i] = A[i+1+i]
    
    vaddpd  %ymm2, %ymm3, %ymm4
    vaddpd  %ymm1, %ymm4, %ymm4    # Sum
    vdivpd  %ymm15, %ymm4, %ymm4   # Divide by 3.0
    
    # Store B[i..i+3]
    leaq    (%r10, %r8, 8), %rsi   # &B[i]
    vmovupd %ymm4, (%rsi)
    
    addq    $4, %r8
    jmp     .L_vec_B
    
.L_scalar_B_epilogue:
    # i is currently the last i processed + 4 (or 1 if loop skipped)
    # We need to finish up to n-2
.L_scalar_B_loop:
    cmpq    %r9, %r8            # if i >= n-2, done
    jge     .L_update_A

    # B[i] = (A[i-1] + A[i] + A[i+1]) * (1/3)
    vmovsd  -8(%rdx, %r8, 8), %xmm0
    vaddsd  (%rdx, %r8, 8), %xmm0, %xmm0
    vaddsd  8(%rdx, %r8, 8), %xmm0, %xmm0
    vmulsd  .LC1_3(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx, %r8, 8)
    
    addq    $1, %r8
    jmp     .L_scalar_B_loop

.L_update_A:
    # === Update A from B ===
    # Same logic, swapping A and B
    
    # Scalar Prologue (i=1)
    vmovsd  (%rcx), %xmm0
    vaddsd  8(%rcx), %xmm0, %xmm0
    vaddsd  16(%rcx), %xmm0, %xmm0
    vmulsd  .LC1_3(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rdx)

    movq    $1, %r8             # i = 1
    
.L_vec_A:
    leaq    4(%r8), %r12
    cmpq    %r9, %r12
    jg      .L_scalar_A_epilogue

    leaq    (%rcx, %r8, 8), %rsi    # &B[i]
    
    vmovupd 8(%rsi), %ymm1
    vmovupd (%rsi), %ymm2
    vmovupd -8(%rsi), %ymm3
    
    vaddpd  %ymm2, %ymm3, %ymm4
    vaddpd  %ymm1, %ymm4, %ymm4
    vdivpd  %ymm15, %ymm4, %ymm4
    
    leaq    (%rdx, %r8, 8), %rsi    # &A[i]
    vmovupd %ymm4, (%rsi)
    
    addq    $4, %r8
    jmp     .L_vec_A

.L_scalar_A_epilogue:
.L_scalar_A_loop:
    cmpq    %r9, %r8
    jge     .L_time_handle

    vmovsd  -8(%rcx, %r8, 8), %xmm0
    vaddsd  (%rcx, %r8, 8), %xmm0, %xmm0
    vaddsd  8(%rcx, %r8, 8), %xmm0, %xmm0
    vmulsd  .LC1_3(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx, %r8, 8)
    
    addq    $1, %r8
    jmp     .L_scalar_A_loop

.L_time_handle:
    decq    %rdi                # tsteps--
    jg      .L_time_loop

.L_done:
    vzeroupper
    ret

.section .rodata
.align 32
.LC3:
    .double 3.0, 3.0, 3.0, 3.0
.LC1_3:
    .double 0.33333333333333333333
