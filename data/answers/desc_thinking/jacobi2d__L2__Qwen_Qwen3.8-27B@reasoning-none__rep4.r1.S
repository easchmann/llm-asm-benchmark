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
    push    %r8
    push    %r9

    # Save arguments to callee-saved registers
    mov     %rdi, %r12      # r12 = tsteps
    mov     %rsi, %r13      # r13 = n
    mov     %rdx, %r14      # r14 = A
    mov     %rcx, %r15      # r15 = B

    # Load the constant 0.2 into an XMM register
    # Use a temporary buffer or encode directly
    # We'll use the immediate form with .double
    movsd   $.Lconst_0.2, %xmm0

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
    # rax = A + (i+1)*n*8

    imul    %r13, %r8, %r10   # r10 = i * n
    shl     $3, %r10          # r10 = i * n * 8
    add     %r14, %r10        # r10 = A + i*n*8

    lea     -1(%r8), %rax     # rax = i-1
    imul    %r13, %rax, %rax  # rax = (i-1)*n
    shl     $3, %rax          # rax = (i-1)*n*8
    add     %r14, %rax        # rax = A + (i-1)*n*8

    lea     1(%r8), %rbx      # rbx = i+1
    imul    %r13, %rbx, %rbx  # rbx = (i+1)*n
    shl     $3, %rbx          # rbx = (i+1)*n*8
    add     %r14, %rbx        # rbx = A + (i+1)*n*8

    # j loop: j from 1 to n-2
    mov     $1, %rcx          # rcx = j = 1

.phase1_inner:
    # rcx = j (1 <= j <= n-2)
    # Compute offset j*8
    shl     $3, %rcx          # Wait, this modifies rcx. We need to be careful.
    # Let me use a different approach: compute j*8 in a register without modifying rcx
    # Actually, let's use imul to compute j*8 in a temp register

    # Let me restructure: save j in r11, compute j*8
    mov     %rcx, %r11        # r11 = j
    imul    $8, %r11, %r11    # r11 = j*8

    # A[i][j] = *(r10 + r11)
    movsd   (%r10, %r11), %xmm2

    # A[i][j-1] = *(r10 + r11 - 8)
    movsd   -8(%r10, %r11), %xmm3

    # A[i][j+1] = *(r10 + r11 + 8)
    movsd   8(%r10, %r11), %xmm4

    # A[i-1][j] = *(rax + r11)
    movsd   (%rax, %r11), %xmm5

    # A[i+1][j] = *(rbx + r11)
    movsd   (%rbx, %r11), %xmm6

    # Sum: xmm2 + xmm3 + xmm4 + xmm5 + xmm6
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2
    addsd   %xmm5, %xmm2
    addsd   %xmm6, %xmm2

    # Multiply by 0.2
    mulsd   %xmm0, %xmm2

    # Store to B[i][j] = *(B + i*n*8 + j*8)
    # B + i*n*8 = r15 + (i*n*8)
    # We have i*n*8 in r10 - r14, but let's just recompute or use a different approach
    # Actually, we can compute B + i*n*8 by taking the offset from A
    # i*n*8 = r10 - r14
    # So B + i*n*8 = r15 + (r10 - r14)
    # But that's two subtractions/additions. Let's just recompute.
    
    # Actually, let me save i*n*8 in a register before overwriting
    # Let me restructure the phase1_inner to be cleaner

    # For now, recompute:
    # i*n*8 + j*8
    # We know i*n*8 = (r10 - r14), but let's just do it directly
    # Actually, let's compute B + i*n*8 + j*8
    # i*n*8 + j*8 = (i*n + j)*8
    # But we have i and j separately.
    
    # Let me just compute the full offset:
    # offset = i*n*8 + j*8
    # We can compute: i*n + j, then multiply by 8
    # But that's more instructions.
    
    # Alternative: We know that B + i*n*8 = r15 + (r10 - r14)
    # So: sub r14, r10 -> gives i*n*8
    #     add r15, r10 -> gives B + i*n*8
    #     add r11, r10 -> gives B + i*n*8 + j*8
    
    # But this modifies r10. Let me use a different register.
    
    # Actually, the cleanest approach: recompute i*n*8 in r11 (but r11 is j*8)
    # Let me use rax temporarily, but rax is A + (i-1)*n*8
    
    # I think the best approach is to compute the B pointer once per i, like we did for A.
    # Let me restructure: compute B + i*n*8 at the start of phase1_outer, just like A + i*n*8
    
    # Actually, let me just restructure the whole thing to be cleaner.
    # For now, let me just do the subtraction approach:
    
    # Save r10 temporarily
    # Actually, let me just compute it directly:
    # B + i*n*8 + j*8
    # = r15 + i*n*8 + j*8
    # We can compute i*n*8 by: imul %r13, %r8 -> i*n, shl $3 -> i*n*8
    # But that's what r10 already was.
    
    # OK let me just restructure. I'll compute both A and B row pointers at the top of phase1_outer.

    # Actually, I realize I'm overcomplicating this. Let me just compute the full address.
    # B[i][j] is at B + i*n*8 + j*8
    # We have i in r8, j in rcx (but rcx might have been modified)
    # Wait, rcx is still j because we used r11 for j*8.
    
    # Let me compute:
    # temp = i*n
    imul    %r13, %r8, %r11   # r11 = i*n (overwrite r11 which was j*8, but we're done with that)
    shl     $3, %r11          # r11 = i*n*8
    add     %r15, %r11        # r11 = B + i*n*8
    # Now add j*8. But we lost j*8. Let me recompute.
    mov     %rcx, %rax        # rax = j (but rax is A + (i-1)*n*8, we're done with that in this iteration)
    # Wait, rax is still needed? No, we already used it for loading A[i-1][j].
    # So rax is free now.
    imul    $8, %rax, %rax    # rax = j*8
    add     %r11, %rax        # rax = B + i*n*8 + j*8
    movsd   %xmm2, (%rax)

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
    imul    %r13, %rax, %rax  # rax = (i-1)*n
    shl     $3, %rax          # rax = (i-1)*n*8
    add     %r15, %rax        # rax = B + (i-1)*n*8

    lea     1(%r8), %rbx      # rbx = i+1
    imul    %r13, %rbx, %rbx  # rbx = (i+1)*n
    shl     $3, %rbx          # rbx = (i+1)*n*8
    add     %r15, %rbx        # rbx = B + (i+1)*n*8

    # j loop
    mov     $1, %rcx          # rcx = j = 1

.phase2_inner:
    # rcx = j (1 <= j <= n-2)
    mov     %rcx, %r11        # r11 = j
    imul    $8, %r11, %r11    # r11 = j*8

    # B[i][j] = *(r10 + r11)
    movsd   (%r10, %r11), %xmm2

    # B[i][j-1] = *(r10 + r11 - 8)
    movsd   -8(%r10, %r11), %xmm3

    # B[i][j+1] = *(r10 + r11 + 8)
    movsd   8(%r10, %r11), %xmm4

    # B[i-1][j] = *(rax + r11)
    movsd   (%rax, %r11), %xmm5

    # B[i+1][j] = *(rbx + r11)
    movsd   (%rbx, %r11), %xmm6

    # Sum
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2
    addsd   %xmm5, %xmm2
    addsd   %xmm6, %xmm2

    # Multiply by 0.2
    mulsd   %xmm0, %xmm2

    # Store to A[i][j] = *(A + i*n*8 + j*8)
    # Compute A + i*n*8 + j*8
    imul    %r13, %r8, %r11   # r11 = i*n
    shl     $3, %r11          # r11 = i*n*8
    add     %r14, %r11        # r11 = A + i*n*8
    mov     %rcx, %rax        # rax = j (rax is free now)
    imul    $8, %rax, %rax    # rax = j*8
    add     %r11, %rax        # rax = A + i*n*8 + j*8
    movsd   %xmm2, (%rax)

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
    pop     %r9
    pop     %r8
    pop     %r11
    pop     %r10
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .align 8
    .Lconst_0.2:
    .double 0.2

    .size jacobi2d, .-jacobi2d
