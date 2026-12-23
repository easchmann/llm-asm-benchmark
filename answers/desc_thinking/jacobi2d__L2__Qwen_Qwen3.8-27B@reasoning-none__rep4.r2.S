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
    # We need to compute B + i*n*8 + j*8
    # i*n*8 is in (r10 - r14), but let's compute it cleanly
    # r10 = A + i*n*8, so i*n*8 = r10 - r14
    # B + i*n*8 = r15 + (r10 - r14)
    # But easier: recompute or use a saved value
    
    # Actually, let's save the row offset for B at the top of the outer loop
    # For now, compute: B + i*n*8 = r15 + i*n*8
    # i*n*8: we can reuse the same computation
    # Let's save i*n*8 in a register at the start of phase1_outer
    
    # Let me restructure: I'll compute B row pointers at the top of phase1_outer
    
    # For now, compute the store address:
    # offset = i*n*8 + j*8
    # We have j*8 in rax
    # i*n*8: imul r13, r8 -> temp, shl 3
    # But we already have r10 = r14 + i*n*8
    # So i*n*8 = r10 - r14
    # B_row = r15 + i*n*8 = r15 + r10 - r14
    
    sub     %r14, %r10        # r10 = i*n*8 (we're done with A row pointer for this iteration)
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
    imul    %r13, %r8, %r10   # r10 = i*n
    shl     $3, %r10          # r10 = i*n*8
    add     %r15, %r10        # r10 = B + i*n*8

    lea     -1(%r8), %rax     # rax = i-1
    imul    %r13, %rax, %r11  # r11 = (i-1)*n
    shl     $3, %r11          # r11 = (i-1)*n*8
    add     %r15, %r11        # r11 = B + (i-1)*n*8

    lea     1(%r8), %rbx      # rbx = i+1
    imul    %r13, %rbx, %rbx  # rbx = (i+1)*n
    shl     $3, %rbx          # rbx = (i+1)*n*8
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
    # i*n*8 = r10 - r15
    # A + i*n*8 = r14 + (r10 - r15)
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
