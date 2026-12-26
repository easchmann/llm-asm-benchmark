.text
.globl trmm

trmm:
    # System V x86-64 calling convention:
    # rdi = m
    # rsi = n
    # xmm0 = alpha
    # rdx = A (const double *)
    # rcx = B (double *)

    # Save callee-saved registers
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15

    # Move arguments to registers
    mov     r12, rdi       # r12 = m
    mov     r13, rsi       # r13 = n
    mov     r14, rdx       # r14 = A base pointer
    mov     r15, rcx       # r15 = B base pointer

    # Broadcast alpha to ymm0 for vector operations
    vmovddup ymm0, xmm0

    # Set up outer loop (i)
    xor     rax, rax       # i = 0

loop_i:
    cmp     rax, r12
    jge     .done          # if i >= m, done

    # Set up middle loop (k): k from i+1 to m-1
    mov     rcx, rax
    inc     rcx            # k = i + 1

    # Precompute base offsets for row i and row k in B
    # B_i_base = B + i*n
    mov     rbx, rax
    imul    rbx, r13       # rbx = i*n
    lea     rbx, [r15 + rbx*8]  # rbx = &B[i][0]

    # B_k_base = B + k*n
    mov     rdx, rcx
    imul    rdx, r13       # rdx = k*n
    lea     rdx, [r15 + rdx*8]  # rdx = &B[k][0]

    # Precompute A base offset for column i: A + i*8
    lea     rsi, [r14 + rax*8]  # rsi = &A[0][i]

loop_k:
    cmp     rcx, r12
    jge     .alpha_phase   # if k >= m, skip to alpha phase

    # Current A pointer: &A[k][i] = A + (k*m + i) * 8
    # rsi = &A[0][i], so we need to add k*m*8
    mov     r8, rcx
    imul    r8, r12        # r8 = k*m
    lea     r9, [rsi + r8*8]  # r9 = &A[k][i]

    # Load and broadcast A[k][i]
    vmovddup ymm1, qword [r9]

    # Vector inner loop over j: j from 0 to n-1, step 4
    mov     r8, 0          # j = 0
    mov     r9, r13        # r9 = n
    and     r9, -4         # r9 = n & ~3 (largest multiple of 4 <= n)

loop_j_vec:
    cmp     r8, r9
    jge     .loop_k_scalar # if j >= n_aligned, go to scalar part

    # B_i[j] is at rbx + j*8
    # B_k[j] is at rdx + j*8
    shl     r8, 3          # r8 = j*8 (for this iteration)
    mov     r10, r8        # save for increment

    vmovupd ymm2, [rbx + r8]   # ymm2 = B[i][j..j+3]
    vmovupd ymm3, [rdx + r8]   # ymm3 = B[k][j..j+3]
    vmulpd  ymm3, ymm3, ymm1   # ymm3 = B[k][j..j+3] * A[k][i]
    vaddpd  ymm2, ymm2, ymm3   # ymm2 += ymm3
    vmovupd [rbx + r8], ymm2   # store back to B[i][j..j+3]

    mov     r8, r10
    add     r8, 4          # j += 4 (in elements)
    cmp     r8, r9
    jb      loop_j_vec

    # Restore r8 to be in elements for scalar loop
    shr     r8, 3          # r8 is now in elements again, but we need to continue from n_aligned

.loop_k_scalar:
    # Scalar inner loop over j: j from n_aligned to n-1
    # r8 should be n_aligned/4 * 4 = n_aligned (in elements)
    # Actually, r8 was last set to a multiple of 4, let's just use a fresh counter
    mov     r8, r13
    and     r8, -4         # r8 = n_aligned (in elements)
    mov     r10, r8        # r10 = start of scalar loop

.loop_k_scalar_inner:
    cmp     r10, r13
    jge     .next_k        # if j >= n, done with k loop

    mov     r11, r10
    shl     r11, 3         # r11 = j*8

    movsd   xmm2, [rbx + r11]   # xmm2 = B[i][j]
    movsd   xmm3, [rdx + r11]   # xmm3 = B[k][j]
    vmulpd  xmm3, xmm3, xmm1    # xmm3 = B[k][j] * A[k][i] (using lower 64 bits of ymm1)
    vaddpd  xmm2, xmm2, xmm3    # xmm2 += xmm3
    movsd   [rbx + r11], xmm2   # store back to B[i][j]

    inc     r10            # j += 1
    jmp     .loop_k_scalar_inner

.next_k:
    # Advance to next k
    inc     rcx
    # Update B_k pointer: add n*8
    lea     rdx, [rdx + r13*8]
    # Update A pointer: add m*8
    lea     r9, [r9 + r12*8]
    jmp     loop_k

.alpha_phase:
    # Now multiply row i of B by alpha
    # rbx = &B[i][0]
    mov     r8, 0          # j = 0
    mov     r9, r13        # r9 = n
    and     r9, -4         # r9 = n_aligned

loop_alpha_vec:
    cmp     r8, r9
    jge     .loop_alpha_scalar

    shl     r8, 3          # r8 = j*8
    mov     r10, r8

    vmovupd ymm2, [rbx + r8]
    vmulpd  ymm2, ymm2, ymm0
    vmovupd [rbx + r8], ymm2

    mov     r8, r10
    add     r8, 4
    cmp     r8, r9
    jb      loop_alpha_vec

.loop_alpha_scalar:
    # Scalar part: j from n_aligned to n-1
    mov     r10, r9
    shr     r10, 3         # r10 = n_aligned/8? No, r9 was in elements.
    # Let me recompute. r9 was n_aligned in elements.
    # After the vector loop, r8 is in elements (we shifted back).
    # Let's just use a fresh counter.
    mov     r10, r13
    and     r10, -4        # r10 = n_aligned in elements

.loop_alpha_scalar_inner:
    cmp     r10, r13
    jge     .next_i

    mov     r11, r10
    shl     r11, 3         # r11 = j*8

    movsd   xmm1, [rbx + r11]
    vmulpd  xmm1, xmm1, xmm0   # multiply by alpha
    movsd   [rbx + r11], xmm1

    inc     r10
    jmp     .loop_alpha_scalar_inner

.next_i:
    # Advance to next i
    inc     rax
    jmp     loop_i

.done:
    # Restore callee-saved registers
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret
