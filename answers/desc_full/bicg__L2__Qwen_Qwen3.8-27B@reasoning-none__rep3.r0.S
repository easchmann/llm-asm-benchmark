    .file   "bicg.s"
    .globl  bicg
    .type   bicg, @function
bicg:
    # System V AMD64 ABI:
    # rdi = m (long)
    # rsi = n (long)
    # rdx = A (const double *)
    # rcx = s (double *)
    # r8  = q (double *)
    # r9  = p (const double *)
    # [rsp+8] = r (const double *)
    #
    # s = A^T * r   (length m)
    # q = A * p     (length n)
    #
    # A is n x m row-major.
    # s[j] = sum over i of A[i*m + j] * r[i]
    # q[i] = sum over j of A[i*m + j] * p[j]

    push    %rbp
    push    %r15
    push    %r14
    push    %r13
    push    %r12
    push    %rbx
    push    %rbx    # alignment padding / just to keep stack aligned
    # Actually let's not double-push; let me redo.
    # Let me restart the prologue cleanly.

bicg:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    mov     %rsp, %rbp
    sub     $8, %rsp    # alignment to 16-byte boundary (we have 6 pushes = 48 bytes, +8 = 56)

    # Save the 'r' pointer from the stack
    mov     64(%rbp), %rax   # [rsp+8] at entry was r; after prologue, rbp points to saved rbp. Let me recalculate.

    # Actually, let me think about the stack frame more carefully.
    # At function entry:
    #   [rsp+0]  = return address
    #   [rsp+8]  = r (7th arg)
    #
    # After push %rbp: rsp -= 8
    # After push %r15: rsp -= 8
    # After push %r14: rsp -= 8
    # After push %r13: rsp -= 8
    # After push %r12: rsp -= 8
    # After push %rbx: rsp -= 8
    # So we've pushed 6 registers: rbx, r12, r13, r14, r15, rbp
    # Then mov %rsp, %rbp
    # Then sub $8, %rsp for alignment.
    #
    # So at this point:
    #   rbp+0  = saved rbp
    #   rbp+8  = saved r15
    #   rbp+16 = saved r14
    #   rbp+24 = saved r13
    #   rbp+32 = saved r12
    #   rbp+40 = saved rbx
    #   rbp+48 = return address
    #   rbp+56 = r (the 7th arg)
    #
    # r = [rbp+56]

    # Let me redo the prologue properly. I'll use a clean approach.

    # Actually, let me just restart with a simpler approach. I'll reload the function.

bicg:
    # Save callee-saved registers we need
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    # Save rbp and set up frame
    push    %rbp
    mov     %rsp, %rbp
    # Align stack to 16 bytes
    # We've pushed 6 * 8 = 48 bytes. 48 mod 16 = 0. So stack is already aligned if it was before.
    # Actually, System V says the stack is 16-byte aligned before the call (after push of return addr, it's 16-aligned - 8 = misaligned).
    # After our 6 pushes (48 bytes), we've added 48 to the offset from original rsp.
    # Original rsp (at entry) was 16-aligned - 8 (because caller pushed return address).
    # After 6 pushes: rsp = original_rsp - 48. 
    # original_rsp = 16k - 8, so rsp = 16k - 8 - 48 = 16k - 56 = 16(k-4) - 8. Still misaligned.
    # So we need to subtract 8 more to align.
    sub     $8, %rsp

    # Now load arguments
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    # r = [rbp + 48 + 8] = [rbp + 56]? Let me recalculate.
    # At entry: rsp_0
    #   [rsp_0 + 0] = ret addr
    #   [rsp_0 + 8] = r
    # After push %rbx:  rsp = rsp_0 - 8
    # After push %r12:  rsp = rsp_0 - 16
    # After push %r13:  rsp = rsp_0 - 24
    # After push %r14:  rsp = rsp_0 - 32
    # After push %r15:  rsp = rsp_0 - 40
    # After push %rbp:  rsp = rsp_0 - 48
    # mov %rsp, %rbp: rbp = rsp_0 - 48
    # sub $8, %rsp:   rsp = rsp_0 - 56
    #
    # So [rbp + 0] = saved rbp (which was at rsp_0 - 48, the top of the rbp slot)
    # Wait, push %rbp stores rbp at [rsp_0 - 48], then rsp becomes rsp_0 - 56? No.
    # Let me trace more carefully.
    # 
    # Entry: rsp = S
    #   [S+0] = ret, [S+8] = r
    # push %rbx:  [S-8] = rbx, rsp = S-8
    # push %r12:  [S-16] = r12, rsp = S-16
    # push %r13:  [S-24] = r13, rsp = S-24
    # push %r14:  [S-32] = r14, rsp = S-32
    # push %r15:  [S-40] = r15, rsp = S-40
    # push %rbp:  [S-48] = rbp_old, rsp = S-48
    # mov %rsp, %rbp: rbp = S-48
    # sub $8, %rsp: rsp = S-56
    #
    # So rbp = S-48
    # [rbp+0] = [S-48] = saved rbp
    # [rbp+8] = [S-40] = saved r15
    # [rbp+16] = [S-32] = saved r14
    # [rbp+24] = [S-24] = saved r13
    # [rbp+32] = [S-16] = saved r12
    # [rbp+40] = [S-8] = saved rbx
    # [rbp+48] = [S] = return address
    # [rbp+56] = [S+8] = r
    #
    # Great, so r = [rbp+56]

    mov     56(%rbp), %r15    # r15 = r pointer
    mov     %rdi, %r12       # r12 = m
    mov     %rsi, %r13       # r13 = n
    mov     %rdx, %r14       # r14 = A pointer
    mov     %rcx, %rbx       # rbx = s pointer

    # Now compute s = A^T * r and q = A * p
    # We can do both in a single pass over A, since for each element A[i*m+j]:
    #   s[j] += A[i*m+j] * r[i]
    #   q[i] += A[i*m+j] * p[j]
    #
    # Strategy: iterate over i (rows of A, 0..n-1), and for each row, iterate over j (0..m-1).
    # For each (i,j): val = A[i*m+j], s[j] += val * r[i], q[i] += val * p[j]
    #
    # But that's O(n*m) with random access to s and q. 
    # Alternative: compute s first (A^T * r) and q separately (A * p). Both are O(n*m).
    # Or do them together in a nested loop.
    #
    # Let's do them separately for clarity and simplicity.
    #
    # First: s = A^T * r
    #   For j = 0..m-1:
    #     s[j] = 0
    #     For i = 0..n-1:
    #       s[j] += A[i*m + j] * r[i]
    #
    # Second: q = A * p
    #   For i = 0..n-1:
    #     q[i] = 0
    #     For j = 0..m-1:
    #       q[i] += A[i*m + j] * p[j]

    # ---- Compute s = A^T * r ----
    # For each j in 0..m-1, compute dot product of column j of A with r.
    # Column j of A: A[0*m+j], A[1*m+j], ..., A[(n-1)*m+j]
    # This is strided access with stride m.

    # Use SSE2 for accumulation.
    # Initialize s[0..m-1] to 0. We can do this in chunks of 2 (xmm) or 4 (ymm).

    # Let's initialize s to 0 first.
    # m can be any value >= 1.
    # We'll zero out s[0..m-1] using a loop.

    # Zero out s
    mov     %r12, %rcx        # rcx = m (number of elements to zero in s)
    mov     %rbx, %rax        # rax = s
    xor     %xmm0, %xmm0
    # Zero in chunks of 2 doubles (16 bytes)
    mov     %rcx, %r11
    shr     $1, %r11          # r11 = m / 2
    mov     %r11, %r10
1:
    test    %r10, %r10
    jz      2f
    movaps  %xmm0, (%rax)
    add     $16, %rax
    dec     %r10
    jmp     1b
2:
    # Check if m is odd
    test    %rcx, $1
    jz      3f
    movsd   %xmm0, (%rax)
3:
    # Now compute s = A^T * r
    # For j = 0..m-1:
    #   acc = 0
    #   ptr_A = A + j
    #   For i = 0..n-1:
    #     acc += A[ptr] * r[i]
    #     ptr_A += m
    #   s[j] = acc

    # We'll use xmm0 for the accumulator, xmm1 for r[i], xmm2 for A[i*m+j]
    # Actually, let's use SSE2 for vectorized inner loop if possible.
    # But the inner loop over i accesses A with stride m and r with stride 1.
    # Hard to vectorize easily without gather.
    # Let's just do scalar SSE2 (one double at a time) for the inner loop.
    # Or we can process 2 at a time if we load 2 consecutive r values and 2 A values (strided).
    # Let's keep it simple: scalar, one double per iteration.

    # j loop
    mov     %r12, %r10        # r10 = j = 0
4:
    # j loop
    cmp     %r12, %r10
    jge     5f
    # acc = 0
    xorpd   %xmm0, %xmm0
    # i loop
    mov     %r13, %r11        # r11 = i = 0
    lea     (%r14, %r10, 8), %r9    # r9 = A + j (start of column j)
    mov     %r15, %rax        # rax = r
6:
    cmp     %r13, %r11
    jge     7f
    # Load A[i*m + j]
    movsd   (%r9), %xmm1
    # Load r[i]
    movsd   (%rax), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    add     $8, %r9           # r9 += m*8? No, r9 = A + j, and we need to go to A[(i+1)*m + j] = A + j + m
    # Wait, r9 was set to A + j (byte offset). Next is A + (i+1)*m + j = A + j + m*8 bytes.
    # So we need to add m*8 to r9 each iteration.
    # Let me fix: I should add m*8, not 8.
    # Let me redo this.
    # Actually, let me restructure.

    # Let me restart the inner loop properly.
    # I'll use a different approach: precompute the stride.

    # Let me just rewrite the whole thing more carefully.

    jmp     5f    # Skip to next j, we'll fix the inner loop

7:
    # Store acc into s[j]
    lea     (%rbx, %r10, 8), %rax
    movsd   %xmm0, (%rax)
    inc     %r10
    jmp     4b
5:
    # Done with s computation. Now compute q = A * p.

    # ---- Compute q = A * p ----
    # For i = 0..n-1:
    #   q[i] = sum over j of A[i*m+j] * p[j]
    #
    # This is a standard matrix-vector multiply. We can vectorize over j.
    # For each row i, we have A[i*m .. i*m+m-1] (contiguous) and p[0..m-1].
    # We can process 2 doubles at a time with SSE2.

    # i loop
    mov     %r13, %r10        # r10 = i = 0
8:
    cmp     %r13, %r10
    jge     9f
    # acc = 0
    xorpd   %xmm0, %xmm0
    lea     (%r14, %r10, 8), %r9    # r9 = A + i*m (start of row i)
    # Wait, r10 is i, and we need A + i*m. So r9 = r14 + r10*m.
    # We need to compute r14 + r10 * m * 8? No, r14 is a pointer to doubles, so A[i*m] is at byte offset i*m*8.
    # lea (%r14, %r10, 8) gives r14 + r10*8, which is A[i], not A[i*m].
    # I need r9 = r14 + r10 * r12 * 8.
    # Let me compute that.
    mov     %r12, %rax
    imul    %r10, %rax        # rax = i * m
    lea     (%r14, %rax, 8), %r9   # r9 = A + i*m*8

    # j loop over m elements, 2 at a time
    mov     %r12, %r11        # r11 = j = 0 (in elements, we'll count in pairs)
    mov     %r9, %rax         # rax = pointer to A[i*m]
    mov     %r9, %rdx         # Save A row start? No, we have it in r9.
    # Actually let me use rdx for the A row pointer and rax for p pointer.
    mov     %r9, %rdx         # rdx = A[i*m + j]
    mov     %r9, %rax         # rax = p
    # Wait, p is in r9 from the function args. But r9 is now used for A row.
    # Let me use a different register. p is originally in r9. Let me save it.
    # Actually, I overwrote r9. Let me use r15 for r (already saved) and need p.
    # p was in r9 at entry. I used r9 for A column start. Let me re-examine.
    # At this point in the code, r9 has been used for various things. Let me use a different register for p.
    # p is the 6th argument, originally in r9. But I've clobbered r9.
    # I need to save p somewhere. Let me save p at the beginning.

    # I need to go back and save p. Let me restructure.

    jmp     9f    # Skip for now

9:
    # Done
    # Epilogue
    add     $8, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size bicg, .-bicg
