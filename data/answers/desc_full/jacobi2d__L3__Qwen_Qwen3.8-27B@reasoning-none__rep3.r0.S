# x86-64 System V ABI
# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# System V x86-64 calling convention:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B
#
# The function repeats tsteps times:
#   For each interior element (1 <= i,j <= n-2):
#     B[i][j] = 0.2 * (A[i][j] + A[i-1][j] + A[i+1][j] + A[i][j-1] + A[i][j+1])
#   Then swap the roles of A and B (compute into the other array).

    .text
    .globl jacobi2d
    .type   jacobi2d, @function

jacobi2d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8

    # Save the original A and B pointers
    # rdx = A, rcx = B
    # We'll use:
    #   r14 = ptrA (current source)
    #   r15 = ptrB (current destination)
    movq    %rdx, %r14
    movq    %rcx, %r15

    # rdi = tsteps
    # rsi = n

    # Load 0.2 as a double
    # 0.2 = 0x3FCCCCCCCCCCCCCC
    movsd   $.LC0, %xmm0

    # Main loop over tsteps
    # We need to do two passes per tstep: A->B and B->A
    # So we can either iterate tsteps and do both, or iterate 2*tsteps and alternate.
    
    # Let's iterate tsteps times, and in each iteration do:
    #   1. Compute B from A
    #   2. Compute A from B
    #   (i.e., swap src/dst after each half)

    # We'll use a loop counter for tsteps
    movq    %rdi, %r13  # r13 = tsteps remaining

.tsteps_loop:
    testq   %r13, %r13
    je      .tsteps_done

    # --- Pass 1: src = r14 (currently A or B), dst = r15 ---
    # Compute dst[i][j] = 0.2*(src[i][j]+src[i-1][j]+src[i+1][j]+src[i][j-1]+src[i][j+1])
    # for i in [1, n-2], j in [1, n-2]

    # Outer loop: i from 1 to n-2
    movq    $1, %r12          # i = 1
    movq    %rsi, %r11        # r11 = n (for limit)
    leaq    -2(%rsi), %r10    # r10 = n-2 (last valid interior i)

.i_loop_p1:
    cmpq    %r12, %r10
    ja      .i_loop_p1_done

    # For row i, compute all interior columns j from 1 to n-2
    movq    %r12, %r8         # current i

    # Compute base offsets:
    # row_offset(i) = i * n * 8 (in bytes)
    # We need:
    #   src[i][j]   at src + i*n*8 + j*8
    #   src[i-1][j] at src + (i-1)*n*8 + j*8
    #   src[i+1][j] at src + (i+1)*n*8 + j*8
    #   dst[i][j]   at dst + i*n*8 + j*8

    # Precompute row pointers for src:
    #   row_i   = r14 + i * n * 8
    #   row_i-1 = r14 + (i-1) * n * 8
    #   row_i+1 = r14 + (i+1) * n * 8
    # And dst row:
    #   dst_row = r15 + i * n * 8

    # Compute i * n
    movq    %r12, %rax
    imulq   %rsi, %rax        # rax = i * n
    shlq    $3, %rax          # rax = i * n * 8 (bytes)

    leaq    -8(%rax), %rcx    # (i-1)*n*8 = i*n*8 - 8*n... wait, this is wrong for byte offsets
    # Actually: (i-1)*n*8 = i*n*8 - n*8
    # Let me redo:
    movq    %r12, %rax
    imulq   %rsi, %rax
    shlq    $3, %rax          # rax = i * n * 8

    # row_i   = r14 + rax
    leaq    (%r14, %rax, 1), %r12  # Wait, I'm reusing r12 which holds i. Let me use different regs.
    
    # Let me restructure. I'll save i in r12, and use rax for computation.
    
    # row_i_ptr   = r14 + i*n*8
    # row_im1_ptr = r14 + (i-1)*n*8 = r14 + i*n*8 - n*8
    # row_ip1_ptr = r14 + (i+1)*n*8 = r14 + i*n*8 + n*8
    # dst_row_ptr = r15 + i*n*8

    # Compute i*n*8 in rax
    movq    %r12, %rax
    imulq   %rsi, %rax
    shlq    $3, %rax          # rax = i * n * 8

    # Compute n*8 in r11? No, r11 = n. Let me use a temp.
    # n*8:
    movq    %rsi, %rbx
    shlq    $3, %rbx          # rbx = n * 8

    # row_i   = r14 + rax
    # row_im1 = r14 + rax - rbx
    # row_ip1 = r14 + rax + rbx
    # dst_row = r15 + rax

    # But I need to keep these. Let me compute them and store in registers.
    # I have: r8=i (already), r12=i (same), r13=tsteps, r14=src, r15=dst, rsi=n, r10=n-2
    # Free regs: rax, rbx (using for n*8), rcx, rdx, r9, r11

    # Let me use:
    #   rax = row_i offset (i*n*8)  -- computed above
    #   rbx = n*8
    # I need 4 pointers: src_im1, src_i, src_ip1, dst_i
    # I can compute them on the fly per column, or precompute.

    # Precompute the four row pointers:
    leaq    (%r14, %rax, 1), %rcx     # rcx = src + i*n*8 (row_i)
    leaq    -(%rbx)(%r14, %rax, 1), %r9  # r9 = src + (i-1)*n*8 (row_im1)
    leaq    (%rbx)(%r14, %rax, 1), %r11 # r11 = src + (i+1)*n*8 (row_ip1) -- but r11 was n, we can overwrite
    leaq    (%r15, %rax, 1), %rdx      # rdx = dst + i*n*8 (dst_row)

    # Now inner loop over j from 1 to n-2
    movq    $1, %rax          # j = 1

.j_loop_p1:
    cmpq    %rax, %r10
    ja      .j_loop_p1_done

    # Load the 5 values:
    #   src[i-1][j] = *(row_im1 + j*8)
    #   src[i][j-1] = *(row_i + (j-1)*8)
    #   src[i][j]   = *(row_i + j*8)
    #   src[i][j+1] = *(row_i + (j+1)*8)
    #   src[i+1][j] = *(row_ip1 + j*8)

    # Compute j*8
    leaq    (%rax, %rax, 1), %rbx   # rbx = 3*j? No. Let me just do j*8.
    # j*8:
    movq    %rax, %rbx
    shlq    $3, %rbx                # rbx = j*8

    # Load the five doubles
    movsd   -8(%r9, %rbx, 1), %xmm1   # src[i-1][j] -- wait, row_im1 is at r9, element j is at r9 + j*8
    # Actually: row_im1 + j*8 = r9 + j*8
    # Let me be more careful:
    # r9 points to src[(i-1)][0]
    # src[(i-1)][j] is at r9 + j*8
    # rcx points to src[i][0]
    # src[i][j] is at rcx + j*8
    # src[i][j-1] is at rcx + (j-1)*8 = rcx + j*8 - 8
    # src[i][j+1] is at rcx + (j+1)*8 = rcx + j*8 + 8
    # r11 points to src[(i+1)][0]
    # src[(i+1)][j] is at r11 + j*8

    # So:
    # src[i-1][j] at r9 + j*8
    # src[i][j-1] at rcx + j*8 - 8
    # src[i][j]   at rcx + j*8
    # src[i][j+1] at rcx + j*8 + 8
    # src[i+1][j] at r11 + j*8

    # Load them:
    # j*8 is in rbx
    movsd   (%r9, %rbx, 1),    %xmm1   # src[i-1][j]
    movsd   -8(%rcx, %rbx, 1), %xmm2   # src[i][j-1]
    movsd   (%rcx, %rbx, 1),   %xmm3   # src[i][j]
    movsd   8(%rcx, %rbx, 1),  %xmm4   # src[i][j+1]
    movsd   (%r11, %rbx, 1),   %xmm5   # src[i+1][j]

    # Sum them
    addsd   %xmm2, %xmm1        # xmm1 = up + left
    addsd   %xmm3, %xmm1        # xmm1 = up + left + center
    addsd   %xmm4, %xmm1        # xmm1 = up + left + center + right
    addsd   %xmm5, %xmm1        # xmm1 = sum of 5

    # Multiply by 0.2
    mulsd   %xmm0, %xmm1

    # Store to dst[i][j] = rdx + j*8
    movsd   %xmm1, (%rdx, %rbx, 1)

    # Increment j
    incq    %rax
    jmp     .j_loop_p1

.j_loop_p1_done:
    # End of inner loop for pass 1
    # Increment i
    incq    %r12
    jmp     .i_loop_p1

.i_loop_p1_done:
    # --- Pass 2: swap src and dst ---
    # Now src = r15 (the one we just wrote), dst = r14 (the original)
    # Wait, no. We computed B from A. Now we need to compute A from B.
    # So src should be B (r15), dst should be A (r14).
    
    # Swap: new_src = r15, new_dst = r14
    # But we need to swap the actual pointers for the next iteration too.
    # Let's do pass 2 with src=r15, dst=r14.

    # --- Pass 2: src = r15, dst = r14 ---
    movq    $1, %r12          # i = 1
    leaq    -2(%rsi), %r10    # r10 = n-2 (recompute in case)

.i_loop_p2:
    cmpq    %r12, %r10
    ja      .i_loop_p2_done

    movq    %r12, %rax
    imulq   %rsi, %rax
    shlq    $3, %rax          # rax = i * n * 8

    movq    %rsi, %rbx
    shlq    $3, %rbx          # rbx = n * 8

    # For pass 2: src = r15, dst = r14
    leaq    (%r15, %rax, 1), %rcx     # rcx = src + i*n*8
    leaq    -(%rbx)(%r15, %rax, 1), %r9  # r9 = src + (i-1)*n*8
    leaq    (%rbx)(%r15, %rax, 1), %r11 # r11 = src + (i+1)*n*8
    leaq    (%r14, %rax, 1), %rdx      # rdx = dst + i*n*8

    movq    $1, %rax          # j = 1

.j_loop_p2:
    cmpq    %rax, %r10
    ja      .j_loop_p2_done

    movq    %rax, %rbx
    shlq    $3, %rbx          # rbx = j*8

    movsd   (%r9, %rbx, 1),    %xmm1   # src[i-1][j]
    movsd   -8(%rcx, %rbx, 1), %xmm2   # src[i][j-1]
    movsd   (%rcx, %rbx, 1),   %xmm3   # src[i][j]
    movsd   8(%rcx, %rbx, 1),  %xmm4   # src[i][j+1]
    movsd   (%r11, %rbx, 1),   %xmm5   # src[i+1][j]

    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1

    mulsd   %xmm0, %xmm1

    movsd   %xmm1, (%rdx, %rbx, 1)

    incq    %rax
    jmp     .j_loop_p2

.j_loop_p2_done:
    incq    %r12
    jmp     .i_loop_p2

.i_loop_p2_done:
    # Swap A and B pointers for next tstep iteration
    # Original: r14 was A, r15 was B
    # After one full iteration (A->B then B->A), the data in r14 is now the updated A,
    # and data in r15 is the intermediate B. But we need to continue:
    # Next iteration should compute from the current "A" (which is r14) to "B" (r15),
    # then back. So actually after both passes, r14 holds the new A values and r15 holds
    # the intermediate B values. For the next tstep, we want to use r14 as source again
    # and r15 as destination. So we don't need to swap! The pointers stay the same.
    
    # Wait, let me reconsider. Initially:
    #   r14 = A (original input)
    #   r15 = B (original input)
    # Pass 1: compute B from A. Now r15 has new B, r14 still has old A.
    # Pass 2: compute A from B (using r15 as src, r14 as dst). Now r14 has new A, r15 has intermediate B.
    # Next tstep: we want to compute new B from new A (r14), then new A from new B (r15).
    # So the roles are the same: src=r14, dst=r15 for first pass, then src=r15, dst=r14 for second.
    # So no swap needed! The pointer assignments remain the same.

    decq    %r13
    jmp     .tsteps_loop

.tsteps_done:
    # Restore registers and return
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size jacobi2d, .-jacobi2d

    .section .rodata
.LC0:
    .value 0x3FCCCCCCCCCCCCCC, 8   # 0.2 as IEEE 754 double

    .section .note.GNU-stack,"",@progbits
