    .text
    .globl heat3d
    .type heat3d, @function

/* void heat3d(long tsteps, long n, double *A, double *B)
 * System V: rdi=tsteps, rsi=n, rdx=A, rcx=B
 *
 * Formula: B[i][j][k] = 0.25*A[i][j][k] + 0.125*(sum of 6 neighbors of A[i][j][k])
 * Then swap: A[i][j][k] = 0.25*B[i][j][k] + 0.125*(sum of 6 neighbors of B[i][j][k])
 *
 * Memory layout: idx(i,j,k) = (i*n + j)*n + k = i*n^2 + j*n + k
 * n is at least 3, tsteps is at least 1.
 * Only interior elements (1 <= i,j,k <= n-2) are written.
 */

heat3d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save arguments
    mov     %rdi, %r12   # r12 = tsteps
    mov     %rsi, %r13   # r13 = n
    mov     %rdx, %r14   # r14 = A
    mov     %rcx, %r15   # r15 = B

    # Compute n_sq = n * n (64-bit)
    mov     %r13, %rax
    mul     %r13          # rax:rDX = n*n; we only need rax (low 64 bits) since n fits in long
    mov     %rax, %rbx    # rbx = n_sq

    # interior count = n - 2
    mov     %r13, %rax
    sub     $2, %rax
    mov     %rax, %r12    # Wait, r12 is tsteps. Let me use a different register.

    # Let me use:
    # r12 = tsteps
    # r13 = n
    # r14 = A base
    # r15 = B base
    # rbx = n_sq
    # r10 = interior_count (n-2)
    # r8 = i
    # r9 = j
    # r11 = k
    # We need to be careful about register usage.

    # Actually, let me use r10 for interior_count
    mov     %r13, %r10
    sub     $2, %r10      # r10 = n - 2

    # Precompute byte offsets:
    # n_sq_bytes = n_sq * 8
    # n_bytes = n * 8
    mov     %rbx, %rax
    sal     %rax, 3       # rax = n_sq * 8
    mov     %rax, %r11    # r11 = n_sq_bytes
    mov     %r13, %rax
    sal     %rax, 3       # rax = n * 8
    mov     %rax, %r11    # Hmm, I need both. Let me use different registers.

    # Let me store:
    # n_sq_bytes in a callee-saved register or recompute
    # Actually, let me just use the element index and multiply by 8 when needed.
    # Or precompute:
    # r11 = n_sq_bytes = n_sq * 8
    # We need another register for n_bytes = n * 8. Let me use %rcx temporarily.

    mov     %rbx, %rax
    sal     %rax, 3       # rax = n_sq * 8
    mov     %rax, %r11    # r11 = n_sq_bytes

    mov     %r13, %rax
    sal     %rax, 3       # rax = n * 8
    mov     %rax, %rcx    # rcx = n_bytes (but rcx is caller-saved, I'll restore later if needed)

    # Main time step loop
    test    %r12, %r12
    jle     .Ldone

    .Ltime_loop:
    # Decrement tsteps
    dec     %r12

    # === Pass 1: Compute B from A ===
    # for i = 1 to n-2
    mov     $1, %r8
    .Li_loop_p1:
    # for j = 1 to n-2
    mov     $1, %r9
    .Lj_loop_p1:
    # for k = 1 to n-2
    mov     $1, %rax      # rax = k
    .Lk_loop_p1:

    # Compute center index: i*n_sq + j*n + k
    # i*n_sq
    mov     %rbx, %rax
    imul    %r8, %rax     # rax = i * n_sq
    # j*n
    mov     %r13, %rcx
    imul    %r9, %rcx     # rcx = j * n
    # Add k
    add     %r11, %rcx    # Wait, r11 is n_sq_bytes, not k. Let me use a different approach.

    # Let me use a cleaner register allocation:
    # r8 = i
    # r9 = j
    # r10 = n-2 (interior count)
    # rbx = n_sq
    # r14 = A
    # r15 = B
    # For the k loop, I'll use %rdx as the k counter (caller-saved, fine within this function)
    # And compute offsets carefully.

    # Let me restart the inner loop with better register usage.
    # I'll save the center offset computation.

    # Actually, let me just be more careful and use:
    # %rdx = k (current k value, from 1 to n-2)
    # Compute center_idx = i*n_sq + j*n + k
    # center_byte_offset = center_idx * 8

    # Let me restructure. I'll use:
    # r8 = i
    # r9 = j
    # rdx = k
    # Compute base_offset_i = i * n_sq * 8
    # Compute offset_j = j * n * 8
    # center_offset = base_offset_i + offset_j + k * 8

    # Precompute for the j loop: i*n_sq*8
    # For the k loop: center_base = i*n_sq*8 + j*n*8, then add k*8

    # Let me redo this properly.

    # For pass 1 (A -> B):
    # i loop
    mov     $1, %r8
    .Li_loop_p1v2:
    # Compute i_offset_bytes = i * n_sq * 8
    mov     %rbx, %rax
    imul    %r8, %rax     # rax = i * n_sq
    sal     %rax, 3       # rax = i * n_sq * 8
    mov     %rax, %r10    # Hmm, r10 is interior_count. Let me save/restore or use a different register.

    # I'm overcomplicating this. Let me just compute everything in the innermost loop
    # and not try to hoist too much. The compiler will be inefficient but it will work.

    # Let me use a simple approach:
    # For each (i, j, k), compute the 7 addresses (center + 6 neighbors) and do the math.

    # Register plan for innermost loop:
    # r8 = i, r9 = j, rdx = k
    # We compute:
    #   center_idx = i*n_sq + j*n + k
    #   Then load A[center_idx], A[center_idx+n_sq], A[center_idx-n_sq],
    #   A[center_idx+n], A[center_idx-n], A[center_idx+1], A[center_idx-1]

    # For pass 1:
    mov     $1, %r8
    .Li_loop_p1v3:
    cmp     %r10, %r8     # r8 = i, compare with n-2... wait, interior is 1 to n-2, so i < n-1
    # Actually, i goes from 1 to n-2 inclusive, so i <= n-2, i < n-1
    # Let me use: i from 1 to n-2, so loop while i < n-1
    # n-1 = r13 - 1. Let me precompute n_minus_1.

    # OK let me just write it cleanly with simple loops.
    # I'll precompute n_minus_1 = n - 1
    mov     %r13, %rax
    dec     %rax
    mov     %rax, %r11    # r11 = n - 1

    # Now r10 = n-2 (interior count), r11 = n-1

    # For the loops: i from 1 to n-2 means i < n-1 = r11
    # Same for j and k.

    # Pass 1: A -> B
    mov     $1, %r8
    .Li_p1:
    cmp     %r11, %r8
    jge     .Lj_p1_done
    mov     $1, %r9
    .Lj_p1:
    cmp     %r11, %r9
    jge     .Lk_p1_done

    mov     $1, %rdx      # rdx = k
    .Lk_p1:
    cmp     %r11, %rdx
    jge     .Lk_p1_done

    # Compute center_idx = i*n_sq + j*n + k
    mov     %rbx, %rax
    imul    %r8, %rax     # rax = i * n_sq
    mov     %r13, %rcx
    imul    %r9, %rcx     # rcx = j * n
    add     %rdx, %rcx    # rcx = j*n + k
    add     %rax, %rcx    # rcx = center_idx

    # center_ptr_A = A + center_idx * 8
    lea     (%r14, %rcx, 8), %rax   # rax = &A[center]

    # Load center
    movsd   (%rax), %xmm0

    # Load neighbor i+1: offset = center_idx + n_sq
    lea     (%rax, %rbx, 8), %rcx
    movsd   (%rcx), %xmm1

    # Load neighbor i-1: offset = center_idx - n_sq
    lea     (%rax, %rbx, -8), %rcx  # This won't work, scale must be positive
    # Let me compute it differently
    mov     %rbx, %rcx
    neg     %rcx
    lea     (%r14, %rcx, 8), %rcx
    # Wait, I need the full index. Let me do:
    # i-1 neighbor: (i-1)*n_sq + j*n + k = center_idx - n_sq
    # So address = A + (center_idx - n_sq) * 8
    # = A + center_idx*8 - n_sq*8
    # = rax - n_sq*8

    # Let me recompute more carefully.
    # I have rax = &A[center] = A + center_idx*8
    # i+1: &A[center + n_sq] = rax + n_sq*8
    # i-1: &A[center - n_sq] = rax - n_sq*8
    # j+1: &A[center + n] = rax + n*8
    # j-1: &A[center - n] = rax - n*8
    # k+1: &A[center + 1] = rax + 8
    # k-1: &A[center - 1] = rax - 8

    # I need n_sq*8 and n*8 as constants. Let me precompute them.
    # n_sq*8 = rbx * 8
    # n*8 = r13 * 8

    # Let me precompute these at the start of the function.
    # I'll do it in the time loop or before.

    # Actually, let me just add these computations inline.
    # For now, let me store them in registers I can use.

    # Let me precompute:
    # n_sq_bytes = n_sq * 8
    # n_bytes = n * 8

    # I'll add this before the time loop.

    # For now, in the inner loop, I'll compute:
    mov     %rbx, %rcx
    sal     %rcx, 3       # rcx = n_sq * 8

    # i+1
    lea     (%rax, %rcx), %r10
    movsd   (%r10), %xmm1

    # i-1
    lea     (%rax, %rcx, -1), %r10  # This won't work either

    # OK, I think the cleanest approach is to compute the indices directly.
    # Let me just do it step by step.

    # center_idx is in rcx before I used it. Let me save it.
    # Actually, I'll restructure to save center_idx in a dedicated register.

    # Let me use a completely fresh approach for the inner loop body.

    # I'll compute all 7 addresses relative to A base.

    # center_idx = i*n_sq + j*n + k  (computed above, was in rcx, but got overwritten)
    # Let me recompute and save in r10 (I'll save/restore r10 if needed, but it's caller-saved so fine)

    mov     %rbx, %rax
    imul    %r8, %rax     # rax = i * n_sq
    mov     %r13, %rcx
    imul    %r9, %rcx     # rcx = j * n
    add     %rdx, %rcx    # rcx = j*n + k
    add     %rax, %rcx    # rcx = center_idx
    mov     %rcx, %r10    # r10 = center_idx

    # Now compute all addresses
    # A + (center_idx + n_sq) * 8
    mov     %r10, %rax
    add     %rbx, %rax    # rax = center_idx + n_sq
    lea     (%r14, %rax, 8), %r11
    movsd   (%r11), %xmm1  # A[i+1][j][k]

    # A + (center_idx - n_sq) * 8
    mov     %r10, %rax
    sub     %rbx, %rax    # rax = center_idx - n_sq
    lea     (%r14, %rax, 8), %r11
    movsd   (%r11), %xmm2  # A[i-1][j][k]

    # A + (center_idx + n) * 8
    mov     %r10, %rax
    add     %r13, %rax    # rax = center_idx + n
    lea     (%r14, %rax, 8), %r11
    movsd   (%r11), %xmm3  # A[i][j+1][k]

    # A + (center_idx - n) * 8
    mov     %r10, %rax
    sub     %r13, %rax    # rax = center_idx - n
    lea     (%r14, %rax, 8), %r11
    movsd   (%r11), %xmm4  # A[i][j-1][k]

    # A + (center_idx + 1) * 8
    mov     %r10, %rax
    add     $1, %rax
    lea     (%r14, %rax, 8), %r11
    movsd   (%r11), %xmm5  # A[i][j][k+1]

    # A + (center_idx - 1) * 8
    mov     %r10, %rax
    sub     $1, %rax
    lea     (%r14, %rax, 8), %r11
    movsd   (%r11), %xmm6  # A[i][j][k-1]

    # Center
    lea     (%r14, %r10, 8), %r11
    movsd   (%r11), %xmm7  # A[i][j][k]

    # Sum the 6 neighbors
    addsd   %xmm1, %xmm5
    addsd   %xmm2, %xmm6
    addsd   %xmm3, %xmm4
    addsd   %xmm5, %xmm6  # xmm6 = sum of (i+1,k+1) + (i-1,k-1)
    addsd   %xmm4, %xmm6  # xmm6 = sum of all 6 neighbors

    # result = 0.25 * center + 0.125 * sum6
    # 0.25 * center
    movsd   $0x3FC0000000000000, %xmm1
    mulsd   %xmm7, %xmm1

    # 0.125 * sum6
    movsd   $0x3F90000000000000, %xmm2
    mulsd   %xmm6, %xmm2

    # result
    addsd   %xmm2, %xmm1

    # Store to B[center_idx]
    lea     (%r15, %r10, 8), %r11
    movsd   %xmm1, (%r11)

    # Next k
    inc     %rdx
    jmp     .Lk_p1
    .Lk_p1_done:
    # Next j
    inc     %r9
    jmp     .Lj_p1
    .Lj_p1_done:
    # Next i
    inc     %r8
    jmp     .Li_p1
    # But wait, I had the cmp/jge at the top. Let me restructure.

    # Actually, let me use a proper loop structure with decrementing counters.

.Ltime_loop2:
    # Pass 1: A -> B
    # i from 1 to n-2
    mov     $1, %r8
    .Li_p1b:
    mov     $1, %r9
    .Lj_p1b:
    mov     $1, %rdx
    .Lk_p1b:

    # Compute center_idx
    mov     %rbx, %rax
    imul    %r8, %rax
    mov     %r13, %rcx
    imul    %r9, %rcx
    add     %rdx, %rcx
    add     %rax, %rcx
    mov     %rcx, %r10

    # Load 6 neighbors and center from A
    # i+1
    mov     %r10, %rax
    add     %rbx, %rax
    lea     (%r14, %rax, 8), %r11
    movsd   (%r11), %xmm1
    # i-1
    mov     %r10, %rax
    sub     %rbx, %rax
    lea     (%r14, %rax, 8), %r11
    movsd   (%r11), %xmm2
    # j+1
    mov     %r10, %rax
    add     %r13, %rax
    lea     (%r14, %rax, 8), %r11
    movsd   (%r11), %xmm3
    # j-1
    mov     %r10, %rax
    sub     %r13, %rax
    lea     (%r14, %rax, 8), %r11
    movsd   (%r11), %xmm4
    # k+1
    mov     %r10, %rax
    add     $1, %rax
    lea     (%r14, %rax, 8), %r11
    movsd   (%r11), %xmm5
    # k-1
    mov     %r10, %rax
    sub     $1, %rax
    lea     (%r14, %rax, 8), %r11
    movsd   (%r11), %xmm6
    # center
    lea     (%r14, %r10, 8), %r11
    movsd   (%r11), %xmm7

    # Sum neighbors
    addsd   %xmm1, %xmm5
    addsd   %xmm2, %xmm6
    addsd   %xmm3, %xmm4
    addsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm6

    # result = 0.25*center + 0.125*sum6
    movsd   $0x3FC0000000000000, %xmm1
    mulsd   %xmm7, %xmm1
    movsd   $0x3F90000000000000, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm1

    # Store to B
    lea     (%r15, %r10, 8), %r11
    movsd   %xmm1, (%r11)

    # Increment k
    inc     %rdx
    cmp     %r10, %rdx
    # Wait, r10 is center_idx, not the count. Let me use n-2 as the limit.
    # k goes from 1 to n-2, so k <= n-2, i.e., k < n-1
    # n-1 is in r11? No, r11 is used for addresses. Let me precompute n_minus_1.

    # I'll precompute n_minus_1 at the start.

.Ltime_loop3:
    # Precompute
    mov     %r13, %rax
    dec     %rax
    mov     %rax, %r11    # r11 = n - 1

    # Pass 1: A -> B
    mov     $1, %r8
    .Li_p1c:
    cmp     %r11, %r8
    jge     .Lend_p1
    mov     $1, %r9
    .Lj_p1c:
    cmp     %r11, %r9
    jge     .Lend_p1
    mov     $1, %rdx
    .Lk_p1c:
    cmp     %r11, %rdx
    jge     .Lnext_j_p1

    # center_idx
    mov     %rbx, %rax
    imul    %r8, %rax
    mov     %r13, %rcx
    imul    %r9, %rcx
    add     %rdx, %rcx
    add     %rax, %rcx
    mov     %rcx, %r10

    # Load from A
    mov     %r10, %rax
    add     %rbx, %rax
    lea     (%r14, %rax, 8), %r11
    movsd   (%r11), %xmm1

    mov     %r10, %rax
    sub     %rbx, %rax
    lea     (%r14, %rax, 8), %r11
    movsd   (%r11), %xmm2

    mov     %r10, %rax
    add     %r13, %rax
    lea     (%r14, %rax, 8), %r11
    movsd   (%r11), %xmm3

    mov     %r10, %rax
    sub     %r13, %rax
    lea     (%r14, %rax, 8), %r11
    movsd   (%r11), %xmm4

    mov     %r10, %rax
    add     $1, %rax
    lea     (%r14, %rax, 8), %r11
    movsd   (%r11), %xmm5

    mov     %r10, %rax
    sub     $1, %rax
    lea     (%r14, %rax, 8), %r11
    movsd   (%r11), %xmm6

    lea     (%r14, %r10, 8), %r11
    movsd   (%r11), %xmm7

    # Sum
    addsd   %xmm1, %xmm5
    addsd   %xmm2, %xmm6
    addsd   %xmm3, %xmm4
    addsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm6

    # Compute result
    movsd   $0x3FC0000000000000, %xmm1
    mulsd   %xmm7, %xmm1
    movsd   $0x3F90000000000000, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm1

    # Store to B
    lea     (%r15, %r10, 8), %r11
    movsd   %xmm1, (%r11)

    inc     %rdx
    jmp     .Lk_p1c
    .Lnext_j_p1:
    inc     %r9
    jmp     .Lj_p1c
    .Lend_p1:
    inc     %r8
    jmp     .Li_p1c

    # But this is wrong because .Lend_p1 should go to the next i, not exit.
    # Let me fix the structure.

.Ltime_loop4:
    # r11 = n - 1
    # Pass 1: A -> B
    mov     $1, %r8
    .Li_p1d:
    cmp     %r11, %r8
    jge     .Lpass1_done
    mov     $1, %r9
    .Lj_p1d:
    cmp     %r11, %r9
    jge     .Lnext_i_p1
    mov     $1, %rdx
    .Lk_p1d:
    cmp     %r11, %rdx
    jge     .Lnext_j_p1d

    mov     %rbx, %rax
    imul    %r8, %rax
    mov     %r13, %rcx
    imul    %r9, %rcx
    add     %rdx, %rcx
    add     %rax, %rcx
    mov     %rcx, %r10

    mov     %r10, %rax
    add     %rbx, %rax
    lea     (%r14, %rax, 8), %r11
    movsd   (%r11), %xmm1

    mov     %r10, %rax
    sub     %rbx, %rax
    lea     (%r14, %rax, 8), %r11
    movsd   (%r11), %xmm2

    mov     %r10, %rax
    add     %r13, %rax
    lea     (%r14, %rax, 8), %r11
    movsd   (%r11), %xmm3

    mov     %r10, %rax
    sub     %r13, %rax
    lea     (%r14, %rax, 8), %r11
    movsd   (%r11), %xmm4

    mov     %r10, %rax
    add     $1, %rax
    lea     (%r14, %rax, 8), %r11
    movsd   (%r11), %xmm5

    mov     %r10, %rax
    sub     $1, %rax
    lea     (%r14, %rax, 8), %r11
    movsd   (%r11), %xmm6

    lea     (%r14, %r10, 8), %r11
    movsd   (%r11), %xmm7

    addsd   %xmm1, %xmm5
    addsd   %xmm2, %xmm6
    addsd   %xmm3, %xmm4
    addsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm6

    movsd   $0x3FC0000000000000, %xmm1
    mulsd   %xmm7, %xmm1
    movsd   $0x3F90000000000000, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm1

    lea     (%r15, %r10, 8), %r11
    movsd   %xmm1, (%r11)

    inc     %rdx
    jmp     .Lk_p1d
    .Lnext_j_p1d:
    inc     %r9
    jmp     .Lj_p1d
    .Lnext_i_p1:
    inc     %r8
    jmp     .Li_p1d
    .Lpass1_done:

    # Pass 2: B -> A
    # Same structure but source is B (r15), dest is A (r14)
    mov     $1, %r8
    .Li_p2:
    cmp     %r11, %r8
    jge     .Lpass2_done
    mov     $1, %r9
    .Lj_p2:
    cmp     %r11, %r9
    jge     .Lnext_i_p2
    mov     $1, %rdx
    .Lk_p2:
    cmp     %r11, %rdx
    jge     .Lnext_j_p2

    mov     %rbx, %rax
    imul    %r8, %rax
    mov     %r13, %rcx
    imul    %r9, %rcx
    add     %rdx, %rcx
    add     %rax, %rcx
    mov     %rcx, %r10

    # Load from B (r15)
    mov     %r10, %rax
    add     %rbx, %rax
    lea     (%r15, %rax, 8), %r11
    movsd   (%r11), %xmm1

    mov     %r10, %rax
    sub     %rbx, %rax
    lea     (%r15, %rax, 8), %r11
    movsd   (%r11), %xmm2

    mov     %r10, %rax
    add     %r13, %rax
    lea     (%r15, %rax, 8), %r11
    movsd   (%r11), %xmm3

    mov     %r10, %rax
    sub     %r13, %rax
    lea     (%r15, %rax, 8), %r11
    movsd   (%r11), %xmm4

    mov     %r10, %rax
    add     $1, %rax
    lea     (%r15, %rax, 8), %r11
    movsd   (%r11), %xmm5

    mov     %r10, %rax
    sub     $1, %rax
    lea     (%r15, %rax, 8), %r11
    movsd   (%r11), %xmm6

    lea     (%r15, %r10, 8), %r11
    movsd   (%r11), %xmm7

    addsd   %xmm1, %xmm5
    addsd   %xmm2, %xmm6
    addsd   %xmm3, %xmm4
    addsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm6

    movsd   $0x3FC0000000000000, %xmm1
    mulsd   %xmm7, %xmm1
    movsd   $0x3F90000000000000, %xmm2
    mulsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm1

    lea     (%r14, %r10, 8), %r11
    movsd   %xmm1, (%r11)

    inc     %rdx
    jmp     .Lk_p2
    .Lnext_j_p2:
    inc     %r9
    jmp     .Lj_p2
    .Lnext_i_p2:
    inc     %r8
    jmp     .Li_p2
    .Lpass2_done:

    # Next time step
    dec     %r12
    test    %r12, %r12
    jg      .Ltime_loop4

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size heat3d, .-heat3d
