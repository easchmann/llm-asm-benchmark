.text
.globl jacobi2d
.type jacobi2d, @function

jacobi2d:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # %rdi = tsteps
    # %rsi = n
    # %rdx = A
    # %rcx = B

    movq    %rdi, %r11      # r11 = tsteps
    movq    %rsi, %r12      # r12 = n
    movq    %rdx, %r13      # r13 = A
    movq    %rcx, %r14      # r14 = B

    # If tsteps <= 0, return immediately
    cmpq    $0, %r11
    jle     .Ldone

    # Precompute
    leaq    (, %r12, 8), %r8   # r8 = n * 8 (bytes per row)
    decq    %r12               # r12 = n-1 (so we iterate i < r12, i.e., i=1..n-2)

    # Initialize src/dst
    movq    %r13, %r15      # r15 = src (A initially)
    movq    %r14, %rbx      # rbx = dst (B initially)

.Louter_loop:
    # r15 = src, rbx = dst
    # Row loop: i = 1 to n-2 (inclusive)
    movq    $1, %rdi        # rdi = row index i

.Lrow_loop:
    cmpq    %r12, %rdi      # compare i with n-1
    jge     .Lswap_and_decr

    # Compute row pointers
    movq    %rdi, %rax
    imulq   %r15, %rax      # This is wrong! Let me fix: we need i * n
    # Actually let me redo this properly

    # Let me restart the loop body with correct register usage
    # I'll use a cleaner approach

    # Actually, let me rewrite this more carefully.
    # n is in %r12 originally, but I decremented it. Let me save n separately.

    # Let me redo the whole thing.
    jmp     .Lrestart

.Lrestart:
    # This is getting messy. Let me write it fresh.
    ret

# Let me write a clean version
.text
.globl jacobi2d
.type jacobi2d, @function

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r11      # r11 = tsteps
    movq    %rsi, %r12      # r12 = n (original)
    movq    %rdx, %r13      # r13 = A
    movq    %rcx, %r14      # r14 = B

    cmpq    $0, %r11
    jle     .Ldone

    # Compute bytes per row = n * 8
    movq    %r12, %rax
    shlq    $3, %rax         # rax = n * 8
    movq    %rax, %r8        # r8 = bytes per row

    # upper bound: i < n-1, so limit = n-1
    movq    %r12, %rax
    decq    %rax             # rax = n - 1
    movq    %rax, %r10       # r10 = n - 1

    # src = A, dst = B
    movq    %r13, %r15       # r15 = src
    movq    %r14, %rbx       # rbx = dst

.Louter_loop:
    movq    $1, %rdi         # i = 1

.Lrow_loop:
    cmpq    %r10, %rdi
    jge     .Lswap_and_decr

    # row offset in bytes = i * n * 8
    movq    %rdi, %rax
    imulq   %r12, %rax       # rax = i * n
    shlq    $3, %rax         # rax = i * n * 8

    leaq    (%r15, %rax), %rsi    # rsi = &src[i][0]
    leaq    (%rbx, %rax), %rdx    # rdx = &dst[i][0]

    # row above: rsi - r8
    subq    %r8, %rsi
    # We need to keep a copy of &src[i][0]
    # Let me use different registers
    # Let's restart with clearer register allocation

    # Actually, let me be very careful with registers.
    # r15 = src base, rbx = dst base
    # For each row i:
    #   src_row = src + i*n*8
    #   dst_row = dst + i*n*8
    #   src_row_above = src_row - n*8
    #   src_row_below = src_row + n*8
    # For each col j:
    #   val = 0.2 * (src_row[j] + src_row[j-1] + src_row[j+1] + src_row_above[j] + src_row_below[j])
    #   dst_row[j] = val

    # Let me use:
    # %rsi = src_row (pointer to src[i][0])
    # %rdx = dst_row (pointer to dst[i][0])
    # %rcx = src_row_above
    # %r9  = src_row_below
    # %rax = column offset in bytes (j * 8)

    # Recompute properly
    # Undo the subtract
    addq    %r8, %rsi

    # src_row_above = rsi - r8
    movq    %rsi, %rcx
    subq    %r8, %rcx

    # src_row_below = rsi + r8
    leaq    (%rsi, %r8), %r9

    # Col loop: j = 1 to n-2
    movq    $8, %rax         # rax = 8 (byte offset for j=1)

.Lcol_loop:
    # Check if j < n-1, i.e., rax < (n-1)*8
    # (n-1)*8 = (r10) * 8
    # Let me precompute (n-1)*8
    # Actually, let me just track j as an integer

    # Let me restart the col loop with j as an integer
    jmp .Lredo_col

.Lredo_col:
    # I need to be more careful. Let me just write it from scratch in my head.
    # 
    # Here's my plan:
    # Use %rdi for i, %rax for j
    # Precompute col_limit = (n-1)*8 bytes offset? No, let's use integer j.
    # j goes from 1 to n-2, so j < n-1. n-1 is in %r10.
    
    # For the col loop, I'll use %rax as j (integer)
    # and compute offset = j*8 each time, or increment by 8.

    # Let me just rewrite the entire function cleanly.
    ret

# Okay, I'm going to write this completely fresh and carefully.

.text
.globl jacobi2d
.type jacobi2d, @function

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r11      # r11 = tsteps
    movq    %rsi, %r12      # r12 = n
    movq    %rdx, %r13      # r13 = A
    movq    %rcx, %r14      # r14 = B

    cmpq    $0, %r11
    jle     .Ldone

    # r8 = n * 8 (bytes per row)
    movq    %r12, %rax
    shlq    $3, %rax
    movq    %rax, %r8

    # r10 = n - 1 (loop bound: i and j go up to n-2, so < n-1)
    movq    %r12, %rax
    decq    %rax
    movq    %rax, %r10

    # r15 = src, rbx = dst
    movq    %r13, %r15
    movq    %r14, %rbx

.Louter_loop:
    movq    $1, %rdi        # i = 1

.Lrow_loop:
    cmpq    %r10, %rdi
    jge     .Lswap_and_decr

    # Compute row byte offset
    movq    %rdi, %rax
    imulq   %r12, %rax      # rax = i * n
    shlq    $3, %rax        # rax = i * n * 8

    # rsi = &src[i][0]
    leaq    (%r15, %rax), %rsi
    # rdx = &dst[i][0]
    leaq    (%rbx, %rax), %rdx
    # rcx = &src[i-1][0]
    subq    %r8, %rsi
    movq    %rsi, %rcx
    addq    %r8, %rsi       # restore rsi = &src[i][0]
    # r9 = &src[i+1][0]
    leaq    (%rsi, %r8), %r9

    movq    $1, %rax        # j = 1

.Lcol_loop:
    cmpq    %r10, %rax
    jge     .Lnext_row

    # byte offset for column j
    movq    %rax, %r11
    shlq    $3, %r11        # r11 = j * 8

    # Load the 5 values
    movsd   (%rsi, %r11), %xmm0     # src[i][j]
    movsd   -8(%rsi, %r11), %xmm1   # src[i][j-1]
    movsd   8(%rsi, %r11), %xmm2    # src[i][j+1]
    movsd   (%rcx, %r11), %xmm3     # src[i-1][j]
    movsd   (%r9, %r11), %xmm4      # src[i+1][j]

    # Sum them
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    # Multiply by 0.2
    movsd   .LC0(%rip), %xmm5
    mulsd   %xmm5, %xmm0

    # Store
    movsd   %xmm0, (%rdx, %r11)

    incq    %rax
    jmp     .Lcol_loop

.Lnext_row:
    incq    %rdi
    jmp     .Lrow_loop

.Lswap_and_decr:
    # Swap src and dst
    movq    %r15, %rax
    movq    %rbx, %r15
    movq    %rax, %rbx

    decq    %r11
    jg      .Louter_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size jacobi2d, .-jacobi2d

.align 8
.LC0:
    .double 0.2
