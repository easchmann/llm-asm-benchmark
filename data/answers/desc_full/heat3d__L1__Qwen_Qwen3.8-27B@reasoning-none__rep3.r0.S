    .text
    .globl heat3d
    .type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# System V: rdi=tsteps, rsi=n, rdx=A, rcx=B

# We'll use AVX for vector loads/stores where possible.
# For simplicity and correctness, we do scalar loops but use SSE/AVX registers
# for arithmetic. The key insight: the update formula is:
#   new = A_center + 0.125*(sum of 6 neighbors - 6*A_center)
#        = 0.125*(sum of 6 neighbors) - 0.5*A_center
# Let's verify:
#   A + 0.125*(N1 - 2A + N2 + N3 - 2A + N4 + N5 - 2A + N6)
#   = A + 0.125*(N1+N2+N3+N4+N5+N6 - 6A)
#   = A - 0.75*A + 0.125*(sum)
#   = 0.25*A + 0.125*(sum of 6 neighbors)
#   = 0.125*(2*A + sum_of_6_neighbors)

# Actually let me recompute:
#   0.125 * (A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k])
#   + 0.125 * (A[i][j+1][k] - 2*A[i][j][k] + A[i][j-1][k])
#   + 0.125 * (A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1])
#   = 0.125*(A[i+1][j][k] + A[i-1][j][k] + A[i][j+1][k] + A[i][j-1][k] + A[i][j][k+1] + A[i][j][k-1])
#     + 0.125*(-6*A[i][j][k])
#   = 0.125*(sum6) - 0.75*A[i][j][k]
#
# Then B[i][j][k] = A[i][j][k] + that = 0.25*A[i][j][k] + 0.125*(sum6)

# So: new_val = 0.25 * center + 0.125 * (sum of 6 neighbors)

heat3d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    mov     %rdi, %r12   # r12 = tsteps
    mov     %rsi, %r13   # r13 = n
    mov     %rdx, %r14   # r14 = A
    mov     %rcx, %r15   # r15 = B

    # Precompute constants: 0.25 and 0.125 as double precision
    # 0.25 = 0x3FC0000000000000
    # 0.125 = 0x3F90000000000000
    movq    $0x3FC0000000000000, %xmm0  # 0.25
    movq    $0x3F90000000000000, %xmm1  # 0.125
    # We'll need to reload these in inner loops, so store them on stack
    # Actually, let's use XMM registers and reload as needed.
    # Better: store constants in memory for repeated use.
    # Let's just reload them each iteration - it's cheap.

    # n is in r13. Interior: 1 to n-2, so count = n-2 values for each of i,j,k.
    # Let interior_count = n - 2
    # We need offsets: 
    #   idx(i,j,k) = (i*n + j)*n + k = i*n^2 + j*n + k
    #   Precompute n^2 as 64-bit? n can be large. Use 64-bit arithmetic.

    # Let's compute n_sq = n*n (64-bit)
    mov     %r13, %rax
    mul     %r13          # rax = n*n, rdx:rax = n*n (64-bit since n is long)
    mov     %rax, %rbx    # rbx = n_sq

    # interior_count = n - 2
    mov     %r13, %rax
    sub     $2, %rax
    mov     %rax, %r12    # Wait, r12 is tsteps. Let me use different registers.
    
    # Let me reorganize register usage:
    # r12 = tsteps
    # r13 = n
    # r14 = A base
    # r15 = B base
    # rbx = n_sq
    # We need: interior_count = n-2

    # Let's save tsteps to stack or use r8-r11 as callee-saved? No, those aren't callee-saved in SysV.
    # Actually in x86-64 SysV: rbp, rbx, r12-r15, rsp are callee-saved. rdi, rsi, rdx, rcx, r8-r11 are caller-saved.
    # So I should save r12-r15 and rbx, rbp, which I already did.
    # But I overwrote r12 with tsteps... wait no, I stored tsteps in r12 at the top. Let me re-check.

    # Going back to start:
    # mov %rdi, %r12  -> r12 = tsteps
    # mov %rsi, %r13  -> r13 = n
    # mov %rdx, %r14  -> r14 = A
    # mov %rcx, %r15  -> r15 = B
    # rbx = n_sq
    # I need a register for interior_count. Let me use r11 (caller-saved, but I'm the only function so it's fine within this function).

    # Actually let me just recompute or use a temp. Let me use r10, r11 as temps.

    # interior_count = n - 2
    mov     %r13, %r10
    sub     $2, %r10      # r10 = n - 2 = interior_count

    # If tsteps == 0, just return (but problem says tsteps >= 1)
    # Main loop over tsteps
    test    %r12, %r12
    jle     .Ldone

    .Ltime_loop:
    # For each time step, do two passes: A->B and B->A

    # Pass 1: compute B from A
    # for i = 1 to n-2
    #   for j = 1 to n-2
    #     for k = 1 to n-2
    #       B[(i*n+j)*n+k] = 0.25*A[(i*n+j)*n+k] + 0.125*(
    #           A[((i+1)*n+j)*n+k] + A[((i-1)*n+j)*n+k]
    #           + A[(i*n+(j+1))*n+k] + A[(i*n+(j-1))*n+k]
    #           + A[(i*n+j)*n+(k+1)] + A[(i*n+j)*n+(k-1)]
    #       )

    # Let's precompute the base offset for i=1: i*n_sq = 1*n_sq = n_sq
    # For i, the offset into A is i * n_sq
    # i ranges from 1 to n-2, so there are (n-2) values of i.

    # Let's use:
    # r8 = i index (1 to n-2)
    # r9 = j index (1 to n-2)
    # r11 = k index (1 to n-2)
    # But we need to compute offsets. Let me use 64-bit offsets.

    # Let's compute for each (i,j,k):
    # center_idx = i*n_sq + j*n + k
    # We'll compute base = i*n_sq + j*n, then k adds 0,1 for neighbors.

    # Let me use a simpler approach with explicit index computation.

    # i loop: i from 1 to n-2
    mov     $1, %r8       # r8 = i
    .Li_loop_p1:
    # j loop: j from 1 to n-2
    mov     $1, %r9       # r9 = j
    .Lj_loop_p1:
    # k loop: k from 1 to n-2
    mov     $1, %r11      # r11 = k
    .Lk_loop_p1:

    # Compute center index: i*n_sq + j*n + k
    # i*n_sq: r8 * rbx
    mov     %rbx, %rax
    imul    %r8, %rax     # rax = i * n_sq
    # j*n
    mov     %r13, %rcx
    imul    %r9, %rcx     # rcx = j * n
    # k
    add     %r11, %rcx    # rcx = j*n + k
    add     %rax, %rcx    # rcx = i*n_sq + j*n + k = center_idx

    # Center pointer: A + center_idx * 8
    lea     (%r14, %rcx, 8), %rax   # rax = &A[center]

    # Load center
    movsd   (%rax), %xmm2

    # Neighbor: i+1: offset = (i+1)*n_sq + j*n + k = center_idx + n_sq
    lea     (%rax, %rbx, 8), %r11    # r11 = &A[center + n_sq]  (since n_sq elements * 8 bytes)
    movsd   (%r11), %xmm3

    # Neighbor: i-1: offset = center_idx - n_sq
    mov     %rbx, %rax
    neg     %rax
    lea     (%r11, %rax, 8), %rax    # rax = &A[center - n_sq]
    movsd   (%rax), %xmm4

    # Neighbor: j+1: offset = center_idx + n
    mov     %r13, %rax
    lea     (%r14, %rcx, 8), %rax    # back to center
    lea     (%rax, %r13, 8), %r11    # r11 = &A[center + n]
    movsd   (%r11), %xmm5

    # Neighbor: j-1: offset = center_idx - n
    mov     %r13, %rax
    neg     %rax
    lea     (%r11, %rax, 8), %rax    # rax = &A[center - n]
    movsd   (%rax), %xmm6

    # Neighbor: k+1: offset = center_idx + 1
    mov     %r13, %rax
    mov     %r13, %rcx    # Hmm, this is getting messy. Let me use the original center address.
    
    # Let me redo more carefully.
    # center_ptr = A + (center_idx * 8)
    # I'll recompute center_ptr each time or save it.

    # Let me restart the inner body more cleanly.

    # Recompute center pointer
    mov     %rbx, %rax
    imul    %r8, %rax         # rax = i*n_sq
    mov     %r13, %rcx
    imul    %r9, %rcx         # rcx = j*n
    add     %r11, %rcx        # rcx = j*n + k
    add     %rax, %rcx        # rcx = center_idx
    lea     (%r14, %rcx, 8), %rax   # rax = center_ptr (A)

    movsd   (%rax), %xmm2     # center

    # i+1 neighbor
    lea     (%rax, %rbx, 8), %r11
    movsd   (%r11), %xmm3

    # i-1 neighbor
    mov     %rbx, %rcx
    neg     %rcx
    lea     (%r11, %rcx, 8), %rcx
    movsd   (%rcx), %xmm4

    # j+1 neighbor
    lea     (%rax, %r13, 8), %r11
    movsd   (%r11), %xmm5

    # j-1 neighbor
    mov     %r13, %rcx
    neg     %rcx
    lea     (%r11, %rcx, 8), %rcx
    movsd   (%rcx), %xmm6

    # k+1 neighbor
    lea     (%rax, 8), %r11
    movsd   (%r11), %xmm7

    # k-1 neighbor
    lea     (%rax, -8), %r11
    movsd   (%r11), %xmm1

    # Compute sum of 6 neighbors
    addsd   %xmm3, %xmm7      # xmm7 = (i+1) + (k+1)
    addsd   %xmm4, %xmm5      # xmm5 = (i-1) + (j+1)
    addsd   %xmm6, %xmm1      # xmm1 = (j-1) + (k-1)
    addsd   %xmm5, %xmm7      # xmm7 = (i+1)+(k+1)+(i-1)+(j+1)
    addsd   %xmm1, %xmm7      # xmm7 = sum of all 6 neighbors

    # result = 0.25 * center + 0.125 * sum6
    # 0.25 * center
    movq    $0x3FC0000000000000, %xmm3   # 0.25
    mulsd   %xmm2, %xmm3                  # xmm3 = 0.25 * center

    # 0.125 * sum6
    movq    $0x3F90000000000000, %xmm4   # 0.125
    mulsd   %xmm7, %xmm4                  # xmm4 = 0.125 * sum6

    # result = xmm3 + xmm4
    addsd   %xmm4, %xmm3                  # xmm3 = result

    # Store to B[center_idx]
    lea     (%r15, %rcx, 8), %rax        # Wait, rcx was overwritten. Let me recompute.
    
    # Hmm, I need to save center_idx. Let me use a different approach.
    # Save center_idx in a register. Let me restructure.

    # Actually, let me just store to B at the same offset.
    # I lost rcx. Let me recompute the offset for B.
    mov     %rbx, %rax
    imul    %r8, %rax
    mov     %r13, %rcx
    imul    %r9, %rcx
    add     %r11, %rcx    # Wait, r11 was overwritten!
    
    # This is getting messy. Let me use a cleaner approach with saved indices.

    # Let me restart the whole thing with better register management.

    .Lk_loop_p1_restart:
    # I'll abort and rewrite.
    jmp     .Ldone  # placeholder to avoid syntax errors during development

    # Let me just write it out properly in the final version.
    .Lk_loop_p1_end:
    # This section is broken, let me rewrite the whole function.

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size heat3d, .-heat3d
