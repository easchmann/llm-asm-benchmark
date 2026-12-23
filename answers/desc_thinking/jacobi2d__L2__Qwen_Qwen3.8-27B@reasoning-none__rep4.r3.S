    .text
    .globl jacobi2d
    .type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# System V x86-64 calling convention:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B

jacobi2d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %r10
    push    %r11

    # Save arguments to callee-saved registers
    mov     %rdi, %r12      # r12 = tsteps
    mov     %rsi, %r13      # r13 = n
    mov     %rdx, %r14      # r14 = A
    mov     %rcx, %r15      # r15 = B

    # Load the constant 0.2 into an XMM register
    # We'll load it from a data section
    movsd   .Lconst_0.2(%rip), %xmm0

    # n-2 = max interior index
    lea     -2(%r13), %r9   # r9 = n-2 (max i and j for interior)

.tsteps_loop:
    # Phase 1: B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
    # for i in 1..n-2, j in 1..n-2

    mov     $1, %r8         # r8 = i = 1

.phase1_outer:
    # r8 = i (current row, 1 <= i <= n-2)
    # Compute pointers for this row and adjacent rows
    # r10 = A + i*n*8
    # r11 = A + (i-1)*n*8
    # rbx = A + (i+1)*n*8

    imul    %r13, %r8, %r10   # r10 = i * n
    shl     $3, %r10          # r10 = i * n * 8
    add     %r14, %r10        # r10 = A + i*n*8

    lea     -1(%r8), %rax     # rax = i-1
    imul    %r13, %rax, %r11  # r11 = (i-1)*n
    shl     $3, %r11          # r11 = (i-1)*n*8
    add     %r14, %r11        # r11 = A + (i-1)*n*8

    lea     1(%r8), %rbx      # rbx = i+1
    imul    %r13, %rbx, %rbx  # rbx = (i+1)*n
    shl     $3, %rbx          # rbx = (i+1)*n*8
    add     %r14, %rbx        # rbx = A + (i+1)*n*8

    # Also compute B row pointers
    # r10 = A + i*n*8, so B row offset = i*n*8 = r10 - r14
    # But let's compute them separately for clarity
    imul    %r13, %r8, %rax   # rax = i*n
    shl     $3, %rax          # rax = i*n*8
    mov     %r15, %r12        # Wait, r12 is tsteps. Let me use a different approach.
    
    # Let me restructure: save the i*n*8 value
    imul    %r13, %r8, %r11   # r11 = i*n (overwriting r11, but we need r11 for A[i-1])
    
    # Let me redo this more carefully
    # We need:
    #   A_row_i   = A + i*n*8
    #   A_row_im1 = A + (i-1)*n*8
    #   A_row_ip1 = A + (i+1)*n*8
    #   B_row_i   = B + i*n*8
    #   B_row_im1 = B + (i-1)*n*8
    #   B_row_ip1 = B + (i+1)*n*8

    # Let me use different registers
    # r10 = i*n*8
    # r11 = (i-1)*n*8
    # rbx = (i+1)*n*8
    # rax = temporary

    imul    %r13, %r8, %rax   # rax = i*n
    shl     $3, %rax          # rax = i*n*8
    mov     %rax, %r10        # r10 = i*n*8
    add     %r14, %r10        # r10 = A + i*n*8

    lea     -1(%r8), %rax     # rax = i-1
    imul    %r13, %rax, %rax  # rax = (i-1)*n
    shl     $3, %rax          # rax = (i-1)*n*8
    mov     %rax, %r11        # r11 = (i-1)*n*8
    add     %r14, %r11        # r11 = A + (i-1)*n*8

    lea     1(%r8), %rax      # rax = i+1
    imul    %r13, %rax, %rax  # rax = (i+1)*n
    shl     $3, %rax          # rax = (i+1)*n*8
    mov     %rax, %rbx        # rbx = (i+1)*n*8
    add     %r14, %rbx        # rbx = A + (i+1)*n*8

    # Now compute B row pointers
    # B_row_i = r15 + i*n*8 = r15 + r10 - r14
    # B_row_im1 = r15 + (i-1)*n*8 = r15 + r11 - r14
    # B_row_ip1 = r15 + (i+1)*n*8 = r15 + rbx - r14

    # For the inner loop, we need B + i*n*8 for storing
    # Let's save these as offsets
    # Actually, let's just compute the store base for B[i]
    # store_base_B = r15 + i*n*8

    # Save i*n*8 in a register for the inner loop
    # We have r10 = A + i*n*8, so i*n*8 = r10 - r14
    # But we'll just recompute or save the offset

    # j loop: j from 1 to n-2
    mov     $1, %rcx          # rcx = j = 1

.phase1_inner:
    # rcx = j (1 <= j <= n-2)
    # Compute offset j*8 in a temp register
    mov     %rcx, %rax        # rax = j
    shl     $3, %rax          # rax = j*8

    # A[i][j] = *(r10 + rax)
    movsd   (%r10, %rax), %xmm2

    # A[i][j-1] = *(r10 + rax - 8)
    movsd   -8(%r10, %rax), %xmm3

    # A[i][j+1] = *(r10 + rax + 8)
    movsd   8(%r10, %rax), %xmm4

    # A[i-1][j] = *(r11 + rax)
    movsd   (%r11, %rax), %xmm5

    # A[i+1][j] = *(rbx + rax)
    movsd   (%rbx, %rax), %xmm6

    # Sum: xmm2 + xmm3 + xmm4 + xmm5 + xmm6
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2
    addsd   %xmm5, %xmm2
    addsd   %xmm6, %xmm2

    # Multiply by 0.2
    mulsd   %xmm0, %xmm2

    # Store to B[i][j] = *(B + i*n*8 + j*8)
    # B + i*n*8 = r15 + i*n*8
    # i*n*8 = r10 - r14 (since r10 = A + i*n*8 = r14 + i*n*8)
    # So B + i*n*8 = r15 + r10 - r14

    sub     %r14, %r10        # r10 = i*n*8
    add     %r15, %r10        # r10 = B + i*n*8
    add     %rax, %r10        # r10 = B + i*n*8 + j*8
    movsd   %xmm2, (%r10)

    # Next j
    inc     %rcx
    cmp     %r9, %rcx         # compare j with n-2
    jle     .phase1_inner

    # Next i
    inc     %r8
    cmp     %r9, %r8          # compare i with n-2
    jle     .phase1_outer

    # Phase 2: A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
    mov     $1, %r8           # r8 = i = 1

.phase2_outer:
    # r8 = i (1 <= i <= n-2)
    # Compute B + i*n*8, B + (i-1)*n*8, B + (i+1)*n*8
    # r10 = B + i*n*8
    # r11 = B + (i-1)*n*8
    # rbx = B + (i+1)*n*8

    imul    %r13, %r8, %rax   # rax = i*n
    shl     $3, %rax          # rax = i*n*8
    mov     %rax, %r10        # r10 = i*n*8
    add     %r15, %r10        # r10 = B + i*n*8

    lea     -1(%r8), %rax     # rax = i-1
    imul    %r13, %rax, %rax  # rax = (i-1)*n
    shl     $3, %rax          # rax = (i-1)*n*8
    mov     %rax, %r11        # r11 = (i-1)*n*8
    add     %r15, %r11        # r11 = B + (i-1)*n*8

    lea     1(%r8), %rax      # rax = i+1
    imul    %r13, %rax, %rax  # rax = (i+1)*n
    shl     $3, %rax          # rax = (i+1)*n*8
    mov     %rax, %rbx        # rbx = (i+1)*n*8
    add     %r15, %rbx        # rbx = B + (i+1)*n*8

    # j loop
    mov     $1, %rcx          # rcx = j = 1

.phase2_inner:
    # rcx = j (1 <= j <= n-2)
    mov     %rcx, %rax        # rax = j
    shl     $3, %rax          # rax = j*8

    # B[i][j] = *(r10 + rax)
    movsd   (%r10, %rax), %xmm2

    # B[i][j-1] = *(r10 + rax - 8)
    movsd   -8(%r10, %rax), %xmm3

    # B[i][j+1] = *(r10 + rax + 8)
    movsd   8(%r10, %rax), %xmm4

    # B[i-1][j] = *(r11 + rax)
    movsd   (%r11, %rax), %xmm5

    # B[i+1][j] = *(rbx + rax)
    movsd   (%rbx, %rax), %xmm6

    # Sum
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2
    addsd   %xmm5, %xmm2
    addsd   %xmm6, %xmm2

    # Multiply by 0.2
    mulsd   %xmm0, %xmm2

    # Store to A[i][j] = *(A + i*n*8 + j*8)
    # A + i*n*8 = r14 + i*n*8
    # i*n*8 = r10 - r15 (since r10 = B + i*n*8 = r15 + i*n*8)
    # So A + i*n*8 = r14 + r10 - r15

    sub     %r15, %r10        # r10 = i*n*8
    add     %r14, %r10        # r10 = A + i*n*8
    add     %rax, %r10        # r10 = A + i*n*8 + j*8
    movsd   %xmm2, (%r10)

    # Next j
    inc     %rcx
    cmp     %r9, %rcx
    jle     .phase2_inner

    # Next i
    inc     %r8
    cmp     %r9, %r8
    jle     .phase2_outer

    # Decrement tsteps
    dec     %r12
    jne     .tsteps_loop

    # Done
    pop     %r11
    pop     %r10
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .rodata
    .align 8
    .Lconst_0.2:
    .double 0.2

    .size jacobi2d, .-jacobi2d
