    .text
    .globl atax
    .type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# Arguments (System V ABI):
#   %rdi = m
#   %rsi = n
#   %rdx = A
#   %rcx = x
#   %r8  = y
#   %r9  = tmp

atax:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register assignments:
    #   %r14 = m
    #   %r15 = n
    #   %rbx = A
    #   %r12 = x
    #   %r13 = y
    #   %r9  = tmp
    #   %r10 = scratch (row pointer)
    #   %r11 = i (row index)
    #   %rax, %rdx, %rcx, %r8 = scratch

    movq    %rdi, %r14      # r14 = m
    movq    %rsi, %r15      # r15 = n
    movq    %rdx, %rbx      # rbx = A
    movq    %rcx, %r12      # r12 = x
    movq    %r8, %r13       # r13 = y
    # %r9 = tmp (kept in r9)

    # Step 1: Zero out y[0..n-1]
    testq   %r15, %r15
    je      .L_y_zero_done

    xorq    %rax, %rax
.L_y_zero_loop:
    cmpq    %r15, %rax
    jge     .L_y_zero_done

    # Check if we can store 4 doubles
    movq    %r15, %rcx
    subq    %rax, %rcx      # rcx = n - rax (remaining)
    cmpq    $4, %rcx
    jl      .L_y_zero_scalar

    # Store 4 zero doubles using YMM
    vpxor   %ymm0, %ymm0, %ymm0
    vmovaps %ymm0, (%r13, %rax, 8)
    addq    $4, %rax
    jmp     .L_y_zero_loop

.L_y_zero_scalar:
    # Store remaining scalar zeros
    cmpq    %r15, %rax
    jge     .L_y_zero_done
    vpxor   %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13, %rax, 8)
    incq    %rax
    jmp     .L_y_zero_loop

.L_y_zero_done:

    # Step 2: Main loop over rows i
    xorq    %r11, %r11      # r11 = i = 0

.L_row_loop:
    cmpq    %r14, %r11
    jge     .L_done

    # Compute row pointer: A + i*n
    movq    %r11, %rax
    imulq   %r15, %rax
    leaq    (%rbx, %rax, 8), %r10   # r10 = &A[i*n]

    # Compute dot product: t = sum_j A[i*n+j] * x[j]
    # Use 2 accumulators (ymm0, ymm1) for ILP

    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1

    # Number of full groups of 4
    movq    %r15, %rcx
    shrq    $2, %rcx          # rcx = n/4

    movq    %r10, %rdx        # rdx = current A pointer
    movq    %r12, %r8         # r8 = current x pointer

.L_dot_inner:
    testq   %rcx, %rcx
    je      .L_dot_inner_done

    # Process 4 doubles
    vmovupd (%rdx), %ymm2
    vmovupd (%r8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # Next 4 doubles (32 bytes = 4 * 8)
    addq    $32, %rdx
    addq    $32, %r8

    vmovupd (%rdx), %ymm2
    vmovupd (%r8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    addq    $32, %rdx
    addq    $32, %r8
    decq    %rcx
    jmp     .L_dot_inner

.L_dot_inner_done:
    # Add accumulators
    vaddpd  %ymm1, %ymm0, %ymm0

    # Handle tail (n % 4 elements)
    movq    %r15, %rax
    andq    $3, %rax          # rax = n % 4

.L_dot_tail:
    testq   %rax, %rax
    je      .L_dot_tail_done

    vmovsd  (%rdx), %xmm2
    vmovsd  (%r8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    addq    $8, %rdx
    addq    $8, %r8
    decq    %rax
    jmp     .L_dot_tail

.L_dot_tail_done:
    # Horizontal sum of ymm0 (4 doubles)
    # ymm0 = [s0, s1, s2, s3]
    # Sum pairs: (s0+s1), (s2+s3), then add

    # Use vextractf128 to get high 64 bits
    # ymm0 = [a, b, c, d]
    # xmm0 = [a, b]
    # xmm1 = [c, d]
    # Sum: a+b, c+d, then (a+b)+(c+d)

    vextractf128 $1, %ymm0, %xmm1
    # Now xmm0 = [a, b], xmm1 = [c, d]
    # Horizontal sum of xmm0: a + b
    # Horizontal sum of xmm1: c + d
    # Then add results

    # For xmm0 = [a, b], we can do:
    #   shufpd to swap lanes, then add
    # Or use vaddps with permute

    # Simpler approach: use vaddpd with permuted version
    # For a pair [x, y]: [x,y] + [y,x] = [x+y, y+x]
    # Then extract low lane

    # Actually, let's use a simpler method:
    # vpermilpd to get [b, a, d, c] from [a, b, c, d]
    # But we have them in separate xmm registers.

    # Let me use: for xmm [a,b], swap to [b,a] then add
    # vshufpd $1 (0x01) with itself? No.
    
    # Use: insert + extract
    # For xmm0 = [a, b]:
    #   vextractf64x1 $1, %xmm0, %xmm2  -> [b]
    #   vextractf64x1 $0, %xmm0, %xmm3  -> [a]
    #   vaddsd %xmm3, %xmm2, %xmm2      -> [a+b]
    
    # This is getting complex. Let me just store to stack and do scalar.

    # Store ymm0 to stack
    subq    $32, %rsp
    vmovups %ymm0, (%rsp)
    
    # Now do scalar horizontal sum
    movsd   0(%rsp), %xmm0    # a
    addsd   8(%rsp), %xmm0    # a+b
    movsd   16(%rsp), %xmm1   # c
    addsd   24(%rsp), %xmm1   # c+d
    addsd   %xmm1, %xmm0      # (a+b)+(c+d)
    
    addq    $32, %rsp
    
    # xmm0 now contains t
    # Store t to tmp[i]
    vmovsd  %xmm0, (%r9, %r11, 8)

    # Now update y: y[j] += A[i][j] * t
    # t is in xmm0, broadcast to ymm2

    # Store t to memory for broadcast
    subq    $16, %rsp
    vmovsd  %xmm0, (%rsp)
    vbroadcastsd (%rsp), %ymm2
    addq    $16, %rsp

    # Reload A row pointer
    movq    %r11, %rax
    imulq   %r15, %rax
    leaq    (%rbx, %rax, 8), %rax    # rax = &A[i*n]

    # Loop over j in chunks of 4
    movq    %r15, %rcx
    shrq    $2, %rcx          # rcx = n/4

    movq    %rax, %rdx        # rdx = current A pointer
    movq    %r13, %r8         # r8 = current y pointer

.L_y_update_vec:
    testq   %rcx, %rcx
    je      .L_y_update_vec_done

    # Load 4 A values
    vmovupd (%rdx), %ymm3
    # Multiply by t
    vmulpd  %ymm3, %ymm2, %ymm3
    # Load 4 y values
    vmovupd (%r8), %ymm4
    # Add
    vaddpd  %ymm4, %ymm3, %ymm3
    # Store back
    vmovupd %ymm3, (%r8)

    addq    $32, %rdx
    addq    $32, %r8
    decq    %rcx
    jmp     .L_y_update_vec

.L_y_update_vec_done:
    # Handle tail
    movq    %r15, %rax
    andq    $3, %rax          # rax = n % 4

.L_y_update_tail:
    testq   %rax, %rax
    je      .L_y_update_tail_done

    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  (%r8), %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8)

    addq    $8, %rdx
    addq    $8, %r8
    decq    %rax
    jmp     .L_y_update_tail

.L_y_update_tail_done:
    # Next row
    incq    %r11
    jmp     .L_row_loop

.L_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size atax, .-atax
