    .text
    .globl jacobi1d
    .type jacobi1d, @function
    .section .rodata
.LC_1_3:
    .value 0x3FC5555555555555  # 1.0/3.0

    .text
jacobi1d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    movq    %rdx, %r12      # r12 = A
    movq    %rcx, %r13      # r13 = B
    movq    %rsi, %r14      # r14 = n
    movq    %rdi, %r15      # r15 = tsteps (remaining)
    
    # Load 1/3.0
    movsd   .LC_1_3(%rip), %xmm0
    
    testq   %r15, %r15
    jle     .Lend_func
    
    # Number of interior points: n - 2
    # We'll use r11 as loop counter for each pass, counting down from n-2 to 1
    # i goes from 1 to n-2 inclusive, so there are (n-2) iterations
    # Let count = n - 2
    
    leaq    -2(%r14), %r11  # r11 = n - 2 (number of interior points)
    # r11 is the count of iterations for each pass
    
.Louter:
    # Pass 1: for i = 1 to n-2: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    # We iterate i from n-2 down to 1 (or 1 up to n-2). Let's do i from 1 to n-2.
    # Use r11 as the loop variable = current value of i, starting at 1, ending at n-2.
    # Actually, let's use a countdown: let j = n-2 down to 1, where i = j.
    # Or simpler: use i from 1 to n-2, with a counter.
    
    # Let's use r10 as i, starting at 1
    movq    $1, %r10        # r10 = i = 1
    
    # Number of iterations = n - 2
    # We'll use r11 as the remaining count
    # Actually, we already set r11 = n-2. Let's use it as count.
    # But we need to save it or reload. Let's just use a separate approach.
    
    # Let's reload count
    leaq    -2(%r14), %r11  # r11 = n - 2 (count)
    
    testq   %r11, %r11
    jle     .Lpass2
    
.Lpass1_loop:
    # i = %r10
    # Compute A[i-1], A[i], A[i+1]
    # A[i-1] is at A + 8*(i-1)
    # A[i] is at A + 8*i
    # A[i+1] is at A + 8*(i+1)
    
    # Use lea to compute addresses
    # A[i-1]: base + index*scale + disp => A + 8*(i-1) = A + 8*i - 8
    # We can do: leaq -8(%r12, %r10, 8), %rax  => r12 + r10*8 - 8
    leaq    -8(%r12, %r10, 8), %rax     # A[i-1]
    leaq    8(%r12, %r10, 8), %rcx      # A[i+1]
    leaq    (%r12, %r10, 8), %r8        # A[i]
    
    movsd   (%rax), %xmm1     # A[i-1]
    movsd   (%r8), %xmm2      # A[i]
    movsd   (%rcx), %xmm3     # A[i+1]
    
    addsd   %xmm2, %xmm1      # A[i-1] + A[i]
    addsd   %xmm3, %xmm1      # + A[i+1]
    mulsd   %xmm0, %xmm1      # / 3.0
    
    # Store to B[i]
    leaq    8(%r13, %r10, 8), %r9       # B[i]
    movsd   %xmm1, (%r9)
    
    incq    %r10
    decq    %r11
    jg      .Lpass1_loop
    
.Lpass2:
    # Pass 2: for i = 1 to n-2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    movq    $1, %r10        # r10 = i = 1
    leaq    -2(%r14), %r11  # r11 = n - 2 (count)
    
    testq   %r11, %r11
    jle     .Louter_end
    
.Lpass2_loop:
    # i = %r10
    # Compute B[i-1], B[i], B[i+1]
    leaq    -8(%r13, %r10, 8), %rax     # B[i-1]
    leaq    8(%r13, %r10, 8), %rcx      # B[i+1]
    leaq    (%r13, %r10, 8), %r8        # B[i]
    
    movsd   (%rax), %xmm1     # B[i-1]
    movsd   (%r8), %xmm2      # B[i]
    movsd   (%rcx), %xmm3     # B[i+1]
    
    addsd   %xmm2, %xmm1      # B[i-1] + B[i]
    addsd   %xmm3, %xmm1      # + B[i+1]
    mulsd   %xmm0, %xmm1      # / 3.0
    
    # Store to A[i]
    leaq    8(%r12, %r10, 8), %r9       # A[i]
    movsd   %xmm1, (%r9)
    
    incq    %r10
    decq    %r11
    jg      .Lpass2_loop
    
.Louter_end:
    decq    %r15
    testq   %r15, %r15
    jg      .Louter
    
.Lend_func:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    
    .size jacobi1d, .-jacobi1d
