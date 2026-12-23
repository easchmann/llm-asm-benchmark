    .text
    .globl heat3d
    .type heat3d, @function

/* void heat3d(long tsteps, long n, double *A, double *B)
 * System V: rdi=tsteps, rsi=n, rdx=A, rcx=B
 *
 * Computes 3D heat equation update for tsteps iterations.
 * For each interior point:
 *   B[i][j][k] = A[i][j][k] 
 *               + 0.125*(A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k])
 *               + 0.125*(A[i][j+1][k] - 2*A[i][j][k] + A[i][j-1][k])
 *               + 0.125*(A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1])
 * Simplified: B[i][j][k] = 0.25*A[i][j][k] + 0.125*(sum of 6 neighbors)
 * Then swap: A gets computed from B similarly.
 *
 * Memory: idx(i,j,k) = (i*n + j)*n + k = i*n^2 + j*n + k
 */

heat3d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %r10
    push    %r11

    # Save arguments
    mov     %rdi, %r12   # r12 = tsteps
    mov     %rsi, %r13   # r13 = n
    mov     %rdx, %r14   # r14 = A
    mov     %rcx, %r15   # r15 = B

    # Compute n_sq = n * n
    mov     %r13, %rax
    mul     %r13          # rax = n*n
    mov     %rax, %rbx    # rbx = n_sq

    # n_minus_1 = n - 1 (loop bound: indices go from 1 to n-2, so < n-1)
    mov     %r13, %rax
    dec     %rax
    mov     %rax, %r10    # r10 = n - 1

    # Precompute byte offsets
    # n_sq_bytes = n_sq * 8
    mov     %rbx, %rax
    shl     $3, %rax
    mov     %rax, %r11    # r11 = n_sq * 8

    # n_bytes = n * 8
    mov     %r13, %rax
    shl     $3, %rax
    mov     %rax, %r9     # r9 = n * 8

    # Preload constants
    # 0.25 = 0x3FC0000000000000
    # 0.125 = 0x3F90000000000000

    # Main time step loop
    test    %r12, %r12
    jle     .Ldone

    .Ltime_loop:
    # Decrement tsteps
    dec     %r12

    # === Pass 1: Compute B from A ===
    # i from 1 to n-2 (i < n-1)
    mov     $1, %r8
    .Li_loop_p1:
    cmp     %r10, %r8
    jge     .Lpass1_done

    # j from 1 to n-2
    mov     $1, %r8
    # Wait, r8 is used for i. Let me use different registers.
    # r8 = i, need separate for j and k.
    # Let me use:
    # r8 = i, r9 is n_bytes... I need to save n_bytes differently.
    # Let me use memory or different register allocation.

    # Actually, let me restructure register usage:
    # r12 = tsteps
    # r13 = n
    # r14 = A
    # r15 = B
    # rbx = n_sq
    # r10 = n - 1
    # r11 = n_sq * 8
    # r9 = n * 8
    # For loops, I'll use:
    # %rdi = i (caller-saved, but we're in a function so it's fine, though better to avoid)
    # Actually, let me use %rax, %rcx, %rdx, %rsi for loop counters within the inner loops.
    # But I need to be careful. Let me use:
    # i: %rax
    # j: %rcx  
    # k: %rdx
    # And compute center index in %rsi

    # Restart with clean register plan:
    # r12 = tsteps, r13 = n, r14 = A, r15 = B, rbx = n_sq, r10 = n-1, r11 = n_sq*8, r9 = n*8
    # Loop counters: rax=i, rcx=j, rdx=k, rsi=center_idx

    mov     $1, %rax
    .Li_loop_p1_v2:
    cmp     %r10, %rax
    jge     .Lpass1_done

    mov     $1, %rcx
    .Lj_loop_p1:
    cmp     %r10, %rcx
    jge     .Lnext_i_p1

    mov     $1, %rdx
    .Lk_loop_p1:
    cmp     %r10, %rdx
    jge     .Lnext_j_p1

    # Compute center_idx = i*n_sq + j*n + k
    mov     %rbx, %rsi
    imul    %rax, %rsi        # rsi = i * n_sq
    mov     %r13, %r8
    imul    %rcx, %r8         # r8 = j * n
    add     %rdx, %r8         # r8 = j*n + k
    add     %rsi, %r8         # r8 = center_idx
    mov     %r8, %rsi         # rsi = center_idx

    # Load 6 neighbors and center from A (r14)
    # A[i+1][j][k]: index = center_idx + n_sq
    mov     %rsi, %rax
    add     %rbx, %rax
    lea     (%r14, %rax, 8), %rcx
    movsd   (%rcx), %xmm1

    # A[i-1][j][k]: index = center_idx - n_sq
    mov     %rsi, %rax
    sub     %rbx, %rax
    lea     (%r14, %rax, 8), %rcx
    movsd   (%rcx), %xmm2

    # A[i][j+1][k]: index = center_idx + n
    mov     %rsi, %rax
    add     %r13, %rax
    lea     (%r14, %rax, 8), %rcx
    movsd   (%rcx), %xmm3

    # A[i][j-1][k]: index = center_idx - n
    mov     %rsi, %rax
    sub     %r13, %rax
    lea     (%r14, %rax, 8), %rcx
    movsd   (%rcx), %xmm4

    # A[i][j][k+1]: index = center_idx + 1
    mov     %rsi, %rax
    add     $1, %rax
    lea     (%r14, %rax, 8), %rcx
    movsd   (%rcx), %xmm5

    # A[i][j][k-1]: index = center_idx - 1
    mov     %rsi, %rax
    sub     $1, %rax
    lea     (%r14, %rax, 8), %rcx
    movsd   (%rcx), %xmm6

    # A[i][j][k]: center
    lea     (%r14, %rsi, 8), %rcx
    movsd   (%rcx), %xmm7

    # Sum the 6 neighbors
    addsd   %xmm1, %xmm5
    addsd   %xmm2, %xmm6
    addsd   %xmm3, %xmm4
    addsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm6

    # result = 0.25 * center + 0.125 * sum6
    movsd   $0x3FC0000000000000, %xmm1
    mulsd   %xmm7, %xmm1

    movsd   $0x3F90000000000000, %xmm2
    mulsd   %xmm6, %xmm2

    addsd   %xmm2, %xmm1

    # Store to B[center_idx]
    lea     (%r15, %rsi, 8), %rcx
    movsd   %xmm1, (%rcx)

    inc     %rdx
    jmp     .Lk_loop_p1
    .Lnext_j_p1:
    inc     %rcx
    jmp     .Lj_loop_p1
    .Lnext_i_p1:
    inc     %rax
    jmp     .Li_loop_p1_v2
    .Lpass1_done:

    # === Pass 2: Compute A from B ===
    mov     $1, %rax
    .Li_loop_p2:
    cmp     %r10, %rax
    jge     .Lpass2_done

    mov     $1, %rcx
    .Lj_loop_p2:
    cmp     %r10, %rcx
    jge     .Lnext_i_p2

    mov     $1, %rdx
    .Lk_loop_p2:
    cmp     %r10, %rdx
    jge     .Lnext_j_p2

    # Compute center_idx = i*n_sq + j*n + k
    mov     %rbx, %rsi
    imul    %rax, %rsi
    mov     %r13, %r8
    imul    %rcx, %r8
    add     %rdx, %r8
    add     %rsi, %r8
    mov     %r8, %rsi

    # Load 6 neighbors and center from B (r15)
    mov     %rsi, %rax
    add     %rbx, %rax
    lea     (%r15, %rax, 8), %rcx
    movsd   (%rcx), %xmm1

    mov     %rsi, %rax
    sub     %rbx, %rax
    lea     (%r15, %rax, 8), %rcx
    movsd   (%rcx), %xmm2

    mov     %rsi, %rax
    add     %r13, %rax
    lea     (%r15, %rax, 8), %rcx
    movsd   (%rcx), %xmm3

    mov     %rsi, %rax
    sub     %r13, %rax
    lea     (%r15, %rax, 8), %rcx
    movsd   (%rcx), %xmm4

    mov     %rsi, %rax
    add     $1, %rax
    lea     (%r15, %rax, 8), %rcx
    movsd   (%rcx), %xmm5

    mov     %rsi, %rax
    sub     $1, %rax
    lea     (%r15, %rax, 8), %rcx
    movsd   (%rcx), %xmm6

    lea     (%r15, %rsi, 8), %rcx
    movsd   (%rcx), %xmm7

    # Sum neighbors
    addsd   %xmm1, %xmm5
    addsd   %xmm2, %xmm6
    addsd   %xmm3, %xmm4
    addsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm6

    # result = 0.25 * center + 0.125 * sum6
    movsd   $0x3FC0000000000000, %xmm1
    mulsd   %xmm7, %xmm1

    movsd   $0x3F90000000000000, %xmm2
    mulsd   %xmm6, %xmm2

    addsd   %xmm2, %xmm1

    # Store to A[center_idx]
    lea     (%r14, %rsi, 8), %rcx
    movsd   %xmm1, (%rcx)

    inc     %rdx
    jmp     .Lk_loop_p2
    .Lnext_j_p2:
    inc     %rcx
    jmp     .Lj_loop_p2
    .Lnext_i_p2:
    inc     %rax
    jmp     .Li_loop_p2
    .Lpass2_done:

    # Next time step
    test    %r12, %r12
    jg      .Ltime_loop

.Ldone:
    pop     %r11
    pop     %r10
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size heat3d, .-heat3d
