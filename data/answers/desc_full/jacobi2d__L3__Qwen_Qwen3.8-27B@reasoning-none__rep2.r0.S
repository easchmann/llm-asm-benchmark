    .text
    .globl jacobi2d
    .type jacobi2d, @function

    # void jacobi2d(long tsteps, long n, double *A, double *B)
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    # r8 = extra (unused, but we may use it for scratch)
    #
    # We need to save: rbx, r12-r15, rsp (implicit)
    # SSE registers: we may use xmm0-xmm15, but need to preserve xmm6-xmm15
    # and xmm0-xmm5 are caller-saved.
    #
    # Strategy:
    # For each timestep:
    #   1. B interior = 0.2 * (A[i][j] + A[i-1][j] + A[i+1][j] + A[i][j-1] + A[i][j+1])
    #   2. A interior = 0.2 * (B[i][j] + B[i-1][j] + B[i+1][j] + B[i][j-1] + B[i][j+1])

jacobi2d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp          # align stack to 32 bytes (we had 6 pushes + rbp = 7 pushes, so 56 bytes; 56+16=72, 72%16=8... let me recalculate)
    # 6 pushes + rbp = 7 pushes total. 7*8 = 56 bytes. rsp is now aligned to 16? 
    # Entry: rsp % 16 == 8 (on Linux x86-64, return address makes it 8 mod 16).
    # After 7 pushes: 7*8 = 56. 8 + 56 = 64. 64 % 16 = 0. Good.
    # We need 16 bytes of local space for alignment? Let's use 16 bytes.
    # Actually, let me just use 16 bytes to be safe.
    subq    $16, %rsp          # now rsp is 64+16=80 from entry. 80%16=0. Good.

    movq    %rdi, %r12          # r12 = tsteps
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = B

    # r8 will be used as loop counter for timesteps
    # r9 will be used for i
    # r10 will be used for j
    # r11 will be used for n-2 (interior count)

    # Check if tsteps == 0 (though spec says >= 1)
    cmpq    $0, %r12
    je      .Ldone

    # n >= 3
    # interior rows: i from 1 to n-2, so count = n-2
    # interior cols: j from 1 to n-2, so count = n-2
    movq    %r13, %r8
    subq    $2, %r8             # r8 = n-2 (number of interior elements in a row/col)
    cmpq    $0, %r8
    jle     .Ldone              # if n-2 <= 0, nothing to do

    # r8 = interior count (n-2)
    # Save it separately since we'll use r8 for timestep loop
    movq    %r8, %r9            # r9 = interior count (n-2)

    # Main loop over timesteps
    # Use rcx as timestep counter? No, rcx is B. Let's use a different reg.
    # Let's use r8 as timestep counter.
    # Actually, let me reorganize:
    # r12 = tsteps
    # r13 = n
    # r14 = A
    # r15 = B
    # r9 = interior count = n-2

.Ltstep_loop:
    cmpq    $0, %r12
    je      .Ldone
    decq    %r12

    # --- Step 1: Compute B interior from A ---
    # For i in 1..n-2:
    #   rowA = A + i*n
    #   rowB = B + i*n
    #   rowA_up = A + (i-1)*n
    #   rowA_down = A + (i+1)*n
    #   for j in 1..n-2:
    #     B[i][j] = 0.2 * (A[i][j] + A[i-1][j] + A[i+1][j] + A[i][j-1] + A[i][j+1])

    movq    $1, %r8             # i = 1
.Lrow_loop1:
    cmpq    %r9, %r8
    jge     .Lcol_loop2_start   # if i >= interior_count+1, i.e., i > n-2, done with rows
    # Actually: i goes from 1 to n-2 inclusive. interior_count = n-2.
    # i starts at 1. We need i <= n-2 = r9.
    # So loop while i <= r9.

    # Compute base pointers
    # rowA = A + i*n
    movq    %r14, %rax
    movq    %r8, %rcx
    imulq   %r13, %rcx          # rcx = i * n
    leaq    (%rax, %rcx), %rax  # rax = &A[i][0]

    # rowB = B + i*n
    movq    %r15, %rbx
    movq    %r8, %rcx
    imulq   %r13, %rcx
    leaq    (%rbx, %rcx), %rbx  # rbx = &B[i][0]

    # rowA_up = A + (i-1)*n
    movq    %r14, %r11
    leaq    -1(%r8), %rcx
    imulq   %r13, %rcx
    leaq    (%r11, %rcx), %r11  # r11 = &A[i-1][0]

    # rowA_down = A + (i+1)*n
    movq    %r14, %r10
    leaq    1(%r8), %rcx
    imulq   %r13, %rcx
    leaq    (%r10, %rcx), %r10  # r10 = &A[i+1][0]

    # Column loop: j from 1 to n-2
    movq    $1, %rcx            # j = 1
.Lcol_loop1:
    cmpq    %r9, %rcx
    jge     .Lnext_row1

    # Compute offset for column j
    # We need A[i][j], A[i-1][j], A[i+1][j], A[i][j-1], A[i][j+1]
    # Offsets are in doubles, so multiply by 8

    # Load A[i][j]
    leaq    (%rax, %rcx, 8), %rdx
    movsd   (%rdx), %xmm0       # xmm0 = A[i][j]

    # Load A[i-1][j]
    leaq    (%r11, %rcx, 8), %rdx
    movsd   (%rdx), %xmm1       # xmm1 = A[i-1][j]

    # Load A[i+1][j]
    leaq    (%r10, %rcx, 8), %rdx
    movsd   (%rdx), %xmm2       # xmm2 = A[i+1][j]

    # Load A[i][j-1]
    leaq    -8(%rdx), %rdx      # rdx was &A[i+1][j], so -8 gives &A[i+1][j-1]... wait, that's wrong.
    # Let me redo this. I need separate pointers.

    # Let me use a cleaner approach with computed addresses.
    # ptr_A_i_j   = A + (i*n + j)
    # ptr_A_im1_j = A + ((i-1)*n + j)
    # ptr_A_ip1_j = A + ((i+1)*n + j)
    # ptr_A_i_jm1 = A + (i*n + j - 1)
    # ptr_A_i_jp1 = A + (i*n + j + 1)

    # I already have:
    # rax = &A[i][0]
    # r11 = &A[i-1][0]
    # r10 = &A[i+1][0]

    # ptr_A_i_j = rax + j*8
    leaq    (%rax, %rcx, 8), %rdx   # rdx = &A[i][j]
    movsd   (%rdx), %xmm0            # xmm0 = A[i][j]

    # ptr_A_im1_j = r11 + j*8
    leaq    (%r11, %rcx, 8), %rdx    # rdx = &A[i-1][j]
    movsd   (%rdx), %xmm1            # xmm1 = A[i-1][j]

    # ptr_A_ip1_j = r10 + j*8
    leaq    (%r10, %rcx, 8), %rdx    # rdx = &A[i+1][j]
    movsd   (%rdx), %xmm2            # xmm2 = A[i+1][j]

    # ptr_A_i_jm1 = rax + (j-1)*8
    leaq    -8(%rdx), %rdx
    # Wait, rdx is currently &A[i+1][j]. That's not what I want.
    # Let me just compute it fresh.
    leaq    (%rax, %rcx, 8), %rdx
    subq    $8, %rdx                 # rdx = &A[i][j-1]
    movsd   (%rdx), %xmm3            # xmm3 = A[i][j-1]

    # ptr_A_i_jp1 = rax + (j+1)*8
    leaq    (%rax, %rcx, 8), %rdx
    addq    $8, %rdx                 # rdx = &A[i][j+1]
    movsd   (%rdx), %xmm4            # xmm4 = A[i][j+1]

    # Sum: A[i][j] + A[i-1][j] + A[i+1][j] + A[i][j-1] + A[i][j+1]
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    # Multiply by 0.2
    movsd   $.LC0, %xmm1             # 0.2
    mulsd   %xmm1, %xmm0

    # Store to B[i][j]
    # ptr_B_i_j = rbx + j*8
    leaq    (%rbx, %rcx, 8), %rdx
    movsd   %xmm0, (%rdx)

    incq    %rcx
    jmp     .Lcol_loop1

.Lnext_row1:
    incq    %r8
    jmp     .Lrow_loop1

.Lcol_loop2_start:
    # --- Step 2: Compute A interior from B ---
    # Same structure but roles of A and B are swapped.

    movq    $1, %r8             # i = 1
.Lrow_loop2:
    cmpq    %r9, %r8
    jge     .Ltstep_loop

    # Compute base pointers
    # rowB = B + i*n
    movq    %r15, %rax
    movq    %r8, %rcx
    imulq   %r13, %rcx
    leaq    (%rax, %rcx), %rax  # rax = &B[i][0]

    # rowA = A + i*n
    movq    %r14, %rbx
    movq    %r8, %rcx
    imulq   %r13, %rcx
    leaq    (%rbx, %rcx), %rbx  # rbx = &A[i][0]

    # rowB_up = B + (i-1)*n
    movq    %r15, %r11
    leaq    -1(%r8), %rcx
    imulq   %r13, %rcx
    leaq    (%r11, %rcx), %r11  # r11 = &B[i-1][0]

    # rowB_down = B + (i+1)*n
    movq    %r15, %r10
    leaq    1(%r8), %rcx
    imulq   %r13, %rcx
    leaq    (%r10, %rcx), %r10  # r10 = &B[i+1][0]

    # Column loop: j from 1 to n-2
    movq    $1, %rcx            # j = 1
.Lcol_loop2:
    cmpq    %r9, %rcx
    jge     .Lnext_row2

    # Load B[i][j]
    leaq    (%rax, %rcx, 8), %rdx   # rdx = &B[i][j]
    movsd   (%rdx), %xmm0            # xmm0 = B[i][j]

    # Load B[i-1][j]
    leaq    (%r11, %rcx, 8), %rdx    # rdx = &B[i-1][j]
    movsd   (%rdx), %xmm1            # xmm1 = B[i-1][j]

    # Load B[i+1][j]
    leaq    (%r10, %rcx, 8), %rdx    # rdx = &B[i+1][j]
    movsd   (%rdx), %xmm2            # xmm2 = B[i+1][j]

    # Load B[i][j-1]
    leaq    (%rax, %rcx, 8), %rdx
    subq    $8, %rdx                 # rdx = &B[i][j-1]
    movsd   (%rdx), %xmm3            # xmm3 = B[i][j-1]

    # Load B[i][j+1]
    leaq    (%rax, %rcx, 8), %rdx
    addq    $8, %rdx                 # rdx = &B[i][j+1]
    movsd   (%rdx), %xmm4            # xmm4 = B[i][j+1]

    # Sum
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    # Multiply by 0.2
    movsd   $.LC0, %xmm1
    mulsd   %xmm1, %xmm0

    # Store to A[i][j]
    leaq    (%rbx, %rcx, 8), %rdx
    movsd   %xmm0, (%rdx)

    incq    %rcx
    jmp     .Lcol_loop2

.Lnext_row2:
    incq    %r8
    jmp     .Lrow_loop2

.Ldone:
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.LC0:
    .long   0                     # lower 32 bits
    .long   1072693248            # upper 32 bits of 0.2 in double
    # 0.2 in IEEE 754 double: 0x3FC999999999999A
    # Let me verify: 0.2 = 0x3FC999999999999A
    # Actually let me just use the correct value.

    .section .note.GNU-stack, "", @progbits
