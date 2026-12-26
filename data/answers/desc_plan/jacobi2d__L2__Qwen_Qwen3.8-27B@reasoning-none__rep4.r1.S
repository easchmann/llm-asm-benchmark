    .section .text
    .globl jacobi2d
    .type jacobi2d, @function

    # Stack constants for 0.2, 1.0, and 2.0
    .section .rodata
.Lconst02:
    .quad 0x3FCA666666666666    # 0.2
    .quad 0x3FCA666666666666    # duplicate for alignment if needed (actually not needed)
.Lconst10:
    .quad 0x3FF0000000000000    # 1.0
    .quad 0x3FF0000000000000
.Lconst20:
    .quad 0x4000000000000000    # 2.0
    .quad 0x4000000000000000
    .section .text

jacobi2d:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    # Save A and B to callee-saved registers
    movq    %rdx, %r12      # r12 = A
    movq    %rcx, %r13      # r13 = B

    # Check for early exit: tsteps < 1 or n < 3
    cmpq    $1, %rdi
    jl      .Lexit
    cmpq    $3, %rsi
    jl      .Lexit

    # Compute row stride in bytes: n * 8
    movq    %rsi, %r8
    imulq   $8, %r8, %r8    # r8 = n * 8 (row stride)

    # m = n - 2 (number of interior columns)
    movq    %rsi, %r9
    subq    $2, %r9         # r9 = m

    # V_count = m / 4, Rem = m % 4
    movq    %r9, %r10
    sarq    $2, %r10        # r10 = V_count
    andq    $3, %r9         # r9 = Rem

    # Load constant 0.2
    # .Lconst02 is 8 bytes. vbroadcastsd broadcasts the first double.
    # We need the address of .Lconst02.
    # Since we are in a shared object or executable, we can use a RIP-relative addressing
    # or load the address. Let's use lea to get the address.
    leaq    .Lconst02(%rip), %rax
    vbroadcastsd (%rax), %ymm6   # ymm6 = 0.2

    # Outer loop: tsteps times
    # rax = loop counter
    movq    %rdi, %rax

.Ltime_loop:
    # === Pass 1: A -> B ===
    # i from 1 to n-2
    # We need row pointers:
    # A_up, A_curr, A_down
    # B_curr
    # We will iterate i from 1 to m (where m = n-2)
    # But note: i goes from 1 to n-2 inclusive.
    # Let's use a counter for the number of rows to process, which is m = n-2.
    movq    %r9, %rcx       # rcx = number of rows to process (m)
    # Wait, r9 is Rem now. We lost m.
    # Let's recalculate m.
    # Actually, m = n-2. We can store m in r11? No, r11 is used later.
    # Let's store m in rsi? No, rsi is n.
    # Let's just use r15 for row loop counter?
    # Let's reassign:
    # r10 = V_count
    # r9  = Rem
    # r8  = row_stride
    # r12 = A_base
    # r13 = B_base
    # rax = time_step_counter
    # r11 = row_loop_counter (m = n-2)
    movq    %rsi, %r11
    subq    $2, %r11        # r11 = m

.Lpass1_rows:
    # For each row i (1 to m), we need:
    # A_up   = A + (i-1)*stride
    # A_curr = A + i*stride
    # A_down = A + (i+1)*stride
    # B_curr = B + i*stride
    # We can maintain these pointers incrementally.
    # Initialize for i=1:
    # A_up   = A + 0
    # A_curr = A + stride
    # A_down = A + 2*stride
    # B_curr = B + stride
    # But we are inside the loop. We need to set them up for the first row.
    # Let's initialize before the row loop.
    # Actually, it's better to initialize pointers once and then increment them.
    
    # Let's restart the row loop setup.
    # We need pointers for the first row (i=1).
    # A_up = A
    # A_curr = A + stride
    # A_down = A + 2*stride
    # B_curr = B + stride

    # Let's use:
    # r14 = A_up
    # r15 = A_curr
    # r11 is m, so we can't use it for A_down.
    # Let's use:
    # r14 = A_up
    # r15 = A_curr
    # rbx = A_down
    # r11 = B_curr? No, r11 is m.
    # Let's use rdx for B_curr? No, rdx is A_base? No, r12 is A_base.
    # Let's use:
    # r14 = A_up
    # r15 = A_curr
    # rbx = A_down
    # rdx = B_curr
    # rax = m (row counter) -- but rax is time steps.
    # Let's use rcx for row counter.
    
    # Initialize for i=1
    movq    %r12, %r14      # A_up = A
    leaq    (%r12, %r8), %r15  # A_curr = A + stride
    leaq    (%r12, %r8, 2), %rbx  # A_down = A + 2*stride
    leaq    (%r13, %r8), %rdx     # B_curr = B + stride

    # Row loop: iterate m times
    movq    %r11, %rcx      # rcx = m
.Lpass1_row_loop:
    # For this row, process columns
    # Vectorized part: j from 1 to 1 + V_count*4 - 1
    # j_start = 1
    # Number of vec iterations = V_count (r10)
    # If V_count > 0, do vector loop.
    movq    $1, %r11        # j = 1
    movq    %r10, %rax      # rax = V_count
    # But rax is time steps. We need a temp.
    # Let's use rsi? No.
    # Let's use rbp? No, rbp is saved but we can use it as temp?
    # Actually, we can use a register that is not critical.
    # Let's save V_count in r10 and use r15? No, r15 is A_curr.
    # Let's just use rax as temp, and save/restore time steps?
    # Or use a different register.
    # Let's use rbx? No, rbx is A_down.
    # Let's use rcx? No, rcx is row counter.
    # Let's use rsi? No.
    # Let's just reload V_count from memory? No.
    # Let's use a local variable on stack?
    # Or use r11? No, r11 is j.
    # Let's use r12? No.
    # Let's use r13? No.
    # Let's use r14? No.
    # Let's use r15? No.
    # Let's use r8? No, r8 is stride.
    # Let's use r9? No, r9 is Rem.
    # Let's use r10? Yes, r10 is V_count.
    # But we need a counter for the vector loop.
    # Let's use rax as the counter, and save/restore rdi (time steps) or use another register.
    # Actually, we can use rsi? No.
    # Let's use rbp? We pushed rbp, but we can use it as a temp if we don't need the stack frame pointer.
    # Since we are not using the stack for anything else, we can use rbp as a temp.
    # But wait, we pushed rbp, so the original rbp is on the stack.
    # We can use rbp as a scratch register.
    movq    %r10, %rbp      # rbp = V_count

.Lpass1_vec:
    # Vector loop: process 4 columns at a time
    # j is in r11
    # A_curr = r15
    # A_up = r14
    # A_down = rbx
    # B_curr = rdx
    
    # Load left: A_curr + (j-1)*8
    leaq    (%r15, %r11, 8), %rax   # rax = A_curr + j*8
    subq    $8, %rax                 # rax = A_curr + (j-1)*8
    vmovupd (%rax), %ymm0            # ymm0 = [A[j-1], A[j], A[j+1], A[j+2]]

    # Load center: A_curr + j*8
    leaq    (%r15, %r11, 8), %rax
    vmovupd (%rax), %ymm1            # ymm1 = [A[j], A[j+1], A[j+2], A[j+3]]

    # Load right: A_curr + (j+1)*8
    leaq    (%r15, %r11, 8), %rax
    addq    $8, %rax                 # rax = A_curr + (j+1)*8
    vmovupd (%rax), %ymm2            # ymm2 = [A[j+1], A[j+2], A[j+3], A[j+4]]

    # Load up: A_up + j*8
    leaq    (%r14, %r11, 8), %rax
    vmovupd (%rax), %ymm3            # ymm3 = [A_up[j], ..., A_up[j+3]]

    # Load down: A_down + j*8
    leaq    (%rbx, %r11, 8), %rax
    vmovupd (%rax), %ymm4            # ymm4 = [A_down[j], ..., A_down[j+3]]

    # Sum: ymm5 = ymm0 + ymm1 + ymm2 + ymm3 + ymm4
    vaddpd  %ymm1, %ymm0, %ymm5
    vaddpd  %ymm2, %ymm5, %ymm5
    vaddpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5

    # Multiply by 0.2
    vmulpd  %ymm6, %ymm5, %ymm5

    # Store to B_curr + j*8
    leaq    (%rdx, %r11, 8), %rax
    vmovupd %ymm5, (%rax)

    # Next j
    addq    $4, %r11
    decq    %rbp
    jnz     .Lpass1_vec

    # Scalar part: process remaining columns (Rem)
    # j starts at 1 + V_count*4
    # Number of elements = Rem (r9)
    movq    %r9, %rbp               # rbp = Rem
.Lpass1_scalar:
    # For each column j, load 5 doubles, sum, multiply by 0.2, store
    leaq    (%r15, %r11, 8), %rax   # A_curr + j*8
    movsd   -8(%rax), %xmm0         # A[j-1]
    movsd   (%rax), %xmm1           # A[j]
    movsd   8(%rax), %xmm2          # A[j+1]
    leaq    (%r14, %r11, 8), %rax   # A_up + j*8
    movsd   (%rax), %xmm3           # A_up[j]
    leaq    (%rbx, %r11, 8), %rax   # A_down + j*8
    movsd   (%rax), %xmm4           # A_down[j]
    
    # Sum
    addsd   %xmm0, %xmm1
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    
    # Multiply by 0.2
    # Need 0.2 in xmm. Let's load from stack or use ymm6.
    # We have ymm6 = 0.2. We can use mulsd with a memory operand?
    # Or move from ymm6 to xmm?
    # Let's just load 0.2 from .Lconst02
    movsd   .Lconst02(%rip), %xmm5
    mulsd   %xmm5, %xmm1
    
    # Store to B_curr + j*8
    leaq    (%rdx, %r11, 8), %rax
    movsd   %xmm1, (%rax)
    
    addq    $1, %r11
    decq    %rbp
    jnz     .Lpass1_scalar

    # End of row i
    # Update pointers for next row
    movq    %r15, %r14      # A_up = A_curr
    movq    %rbx, %r15      # A_curr = A_down
    addq    %r8, %rbx       # A_down += stride
    addq    %r8, %rdx       # B_curr += stride

    decq    %rcx
    jnz     .Lpass1_row_loop

    # === Pass 2: B -> A ===
    # Similar, but read from B, write to A.
    # Swap roles:
    # B_up, B_curr, B_down
    # A_curr (for writing)
    
    # Initialize for i=1
    movq    %r13, %r14      # B_up = B
    leaq    (%r13, %r8), %r15  # B_curr = B + stride
    leaq    (%r13, %r8, 2), %rbx  # B_down = B + 2*stride
    leaq    (%r12, %r8), %rdx     # A_curr = A + stride (for writing)

    movq    %r11, %rcx      # rcx = m
.Lpass2_row_loop:
    # For this row, process columns
    movq    $1, %r11        # j = 1
    movq    %r10, %rbp      # rbp = V_count

.Lpass2_vec:
    # Load left: B_curr + (j-1)*8
    leaq    (%r15, %r11, 8), %rax   # rax = B_curr + j*8
    subq    $8, %rax                 # rax = B_curr + (j-1)*8
    vmovupd (%rax), %ymm0            # ymm0 = [B[j-1], B[j], B[j+1], B[j+2]]

    # Load center: B_curr + j*8
    leaq    (%r15, %r11, 8), %rax
    vmovupd (%rax), %ymm1            # ymm1 = [B[j], B[j+1], B[j+2], B[j+3]]

    # Load right: B_curr + (j+1)*8
    leaq    (%r15, %r11, 8), %rax
    addq    $8, %rax                 # rax = B_curr + (j+1)*8
    vmovupd (%rax), %ymm2            # ymm2 = [B[j+1], B[j+2], B[j+3], B[j+4]]

    # Load up: B_up + j*8
    leaq    (%r14, %r11, 8), %rax
    vmovupd (%rax), %ymm3            # ymm3 = [B_up[j], ..., B_up[j+3]]

    # Load down: B_down + j*8
    leaq    (%rbx, %r11, 8), %rax
    vmovupd (%rax), %ymm4            # ymm4 = [B_down[j], ..., B_down[j+3]]

    # Sum: ymm5 = ymm0 + ymm1 + ymm2 + ymm3 + ymm4
    vaddpd  %ymm1, %ymm0, %ymm5
    vaddpd  %ymm2, %ymm5, %ymm5
    vaddpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5

    # Multiply by 0.2
    vmulpd  %ymm6, %ymm5, %ymm5

    # Store to A_curr + j*8
    leaq    (%rdx, %r11, 8), %rax
    vmovupd %ymm5, (%rax)

    # Next j
    addq    $4, %r11
    decq    %rbp
    jnz     .Lpass2_vec

    # Scalar part: process remaining columns (Rem)
    movq    %r9, %rbp               # rbp = Rem
.Lpass2_scalar:
    leaq    (%r15, %r11, 8), %rax   # B_curr + j*8
    movsd   -8(%rax), %xmm0         # B[j-1]
    movsd   (%rax), %xmm1           # B[j]
    movsd   8(%rax), %xmm2          # B[j+1]
    leaq    (%r14, %r11, 8), %rax   # B_up + j*8
    movsd   (%rax), %xmm3           # B_up[j]
    leaq    (%rbx, %r11, 8), %rax   # B_down + j*8
    movsd   (%rax), %xmm4           # B_down[j]
    
    addsd   %xmm0, %xmm1
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    
    movsd   .Lconst02(%rip), %xmm5
    mulsd   %xmm5, %xmm1
    
    leaq    (%rdx, %r11, 8), %rax
    movsd   %xmm1, (%rax)
    
    addq    $1, %r11
    decq    %rbp
    jnz     .Lpass2_scalar

    # End of row i
    movq    %r15, %r14      # B_up = B_curr
    movq    %rbx, %r15      # B_curr = B_down
    addq    %r8, %rbx       # B_down += stride
    addq    %r8, %rdx       # A_curr += stride

    decq    %rcx
    jnz     .Lpass2_row_loop

    # End of time step
    decq    %rax
    jnz     .Ltime_loop

.Lexit:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size jacobi2d, .-jacobi2d
