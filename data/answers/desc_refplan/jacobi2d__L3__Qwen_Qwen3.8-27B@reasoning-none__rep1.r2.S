    .text
    .globl jacobi2d
    .type jacobi2d, @function

    .section .rodata
    .align 8
.Lzero_point_two:
    .double 0.2

jacobi2d:
    pushq   %rbx
    pushq   %r12

    # tsteps in rdi, n in rsi, A in rdx, B in rcx
    # rdi = 2 * tsteps (total half-steps)
    leaq    (%rdi, %rdi), %rdi

    # rdx = A, rcx = B
    # n is in rsi, keep it

    # Precompute 8*n for row stride
    movq    %rsi, %rax
    leaq    (%rax, %rax, 8), %rax   # 9*n
    subq    %rsi, %rax               # 8*n
    movq    %rax, %rbx               # rbx = 8*n (row stride)

    # ymm15 = broadcast of 0.2
    vmovapd .Lzero_point_two(%rip), %ymm15

.Lhalfstep_loop:
    testq   %rdi, %rdi
    je      .Ldone_all

    # For this half-step: source = rdx, dest = rcx
    # Initialize row pointers for i=1
    # Source row i-1 (i=0): rdx + 0
    # Source row i   (i=1): rdx + 8*n = rdx + rbx
    # Source row i+1 (i=2): rdx + 2*8*n = rdx + 2*rbx
    # Dest row i     (i=1): rcx + 8*n = rcx + rbx

    movq    %rdx, %r12       # r12 = source row i-1 (will point to row i-1 as we iterate)
    leaq    (%rdx, %rbx), %r10   # r10 = source row i (row 1)
    leaq    (%rdx, %rbx, 2), %r11 # r11 = source row i+1 (row 2)
    leaq    (%rcx, %rbx), %r8     # r8 = dest row i (row 1)

    # n in rsi, interior rows: i from 1 to n-2 (inclusive)
    # So loop count for rows = n - 2
    leaq    -2(%rsi), %r9      # r9 = n-2, the number of interior rows

    # We'll iterate r9 times for the rows
    testq   %r9, %r9
    je      .Lskip_rows

.Lrow_loop:
    # For this row, process interior columns j=1 to n-2
    # Vector part: j from 1 to n-5 (inclusive), step 4
    # The vector processes 4 doubles. Starting at column s, it reads s-1, s, s+1, s+2, s+3
    # The rightmost needed neighbor is (s+3)+1 = s+4. We need s+4 <= n-1, so s <= n-5.
    
    # Compute the end column for vector part: n-5
    # If n-5 < 1, no vector part.
    leaq    -5(%rsi), %rax      # rax = n-5, the last starting column for vector

    # j starts at 1
    # We'll use a loop: while j <= n-5
    # But we need to be careful: n-5 might be less than 1.
    # If n <= 5, no vector part.

    cmpq    $1, %rax
    jl      .Lscalar_part

    # Vector part: j from 1 to rax (n-5), step 4
    # Starting at s=1, the blocks start at 1, 5, 9, ...
    # We need to process starting columns 1, 5, 9, ... up to <= n-5.
    
    # Use r13 for the column offset (in doubles, starting at 1).
    movq    $1, %r13       # r13 = 1 (starting column, in doubles)

.Lvec_loop:
    # Check if r13 (starting col) <= n-5
    cmpq    %rax, %r13
    jg      .Lscalar_part

    # rax_temp = 8 * r13
    movq    %r13, %r14
    leaq    (%r14, %r14, 8), %r14   # 9*r13
    subq    %r13, %r14               # 8*r13

    # Load left:  (r10 + r14 - 8)
    vlddqu  -8(%r10, %r14), %ymm0
    # Load center: (r10 + r14)
    vlddqu  (%r10, %r14), %ymm1
    # Load right:  (r10 + r14 + 8)
    vlddqu  8(%r10, %r14), %ymm2
    # Load up:     (r12 + r14)
    vlddqu  (%r12, %r14), %ymm3
    # Load down:   (r11 + r14)
    vlddqu  (%r11, %r14), %ymm4

    # Sum: ymm0 + ymm1 + ymm2 + ymm3 + ymm4
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0

    # Multiply by 0.2
    vmulpd  %ymm15, %ymm0, %ymm0

    # Store to dest row i, col r13: (r8 + r14)
    vstddqu %ymm0, (%r8, %r14)

    # Next 4 columns
    addq    $4, %r13
    jmp     .Lvec_loop

.Lscalar_part:
    # Scalar part: process remaining columns from r13 to n-2 (inclusive)
    # n-2 is the last interior column.
    leaq    -2(%rsi), %rax      # rax = n-2

    # If r13 > rax, no scalar part
    cmpq    %rax, %r13
    jg      .Ladvance_row

.Lscalar_loop:
    # Process column r13 (single double)
    # Left:  A[i][j-1] = *(r10 + 8*r13 - 8)
    # Center: A[i][j] = *(r10 + 8*r13)
    # Right: A[i][j+1] = *(r10 + 8*r13 + 8)
    # Up:    A[i-1][j] = *(r12 + 8*r13)
    # Down:  A[i+1][j] = *(r11 + 8*r13)

    movq    %r13, %r14
    leaq    (%r14, %r14, 8), %r14   # 9*r13
    subq    %r13, %r14               # 8*r13

    movsd   -8(%r10, %r14), %xmm0
    movsd   (%r10, %r14), %xmm1
    movsd   8(%r10, %r14), %xmm2
    movsd   (%r12, %r14), %xmm3
    movsd   (%r11, %r14), %xmm4

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    mulsd   .Lzero_point_two(%rip), %xmm0

    movsd   %xmm0, (%r8, %r14)

    addq    $1, %r13
    cmpq    %rax, %r13
    jle     .Lscalar_loop

.Ladvance_row:
    # Advance row pointers
    # Before increment:
    #   r12 = source row i-1
    #   r10 = source row i
    #   r11 = source row i+1
    #   r8  = dest row i
    # After processing, for next row i+1:
    #   r12 should be source row i  (old r10)
    #   r10 should be source row i+1 (old r11)
    #   r11 should be source row i+2 (old r11 + stride)
    #   r8  should be dest row i+1 (old r8 + stride)

    movq    %r10, %r12       # r12 = old r10 (source row i)
    movq    %r11, %r10       # r10 = old r11 (source row i+1)
    addq    %rbx, %r11       # r11 = old r11 + stride (source row i+2)
    addq    %rbx, %r8        # r8 = old r8 + stride (dest row i+1)

    # Decrement row counter
    decq    %r9
    jne     .Lrow_loop

.Lskip_rows:
    # Swap source and dest for next half-step
    xchgq   %rdx, %rcx

    decq    %rdi
    jmp     .Lhalfstep_loop

.Ldone_all:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret

    .section .note.GNU-stack,"",@progbits
