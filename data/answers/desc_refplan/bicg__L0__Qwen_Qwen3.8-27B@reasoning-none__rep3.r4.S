.text
.globl bicg
.type bicg, @function

bicg:
    # System V x86-64 calling convention:
    #   rdi = m
    #   rsi = n
    #   rdx = A
    #   rcx = s
    #   r8  = q
    #   r9  = p
    #   8(%rsp) = r

    movq  8(%rsp), %r10        # r10 = r pointer
    movq  %rdi, %r12           # r12 = m
    movq  %rdi, %r11
    andq  $-4, %r11            # r11 = m & ~3
    movq  %r11, %r15           # r15 = saved m & ~3

    # --- Phase 1: Clear s[0..m-1] to 0 ---
    # Vector part: m & ~3 elements
    testq %r11, %r11
    jz    .Lclear_tail

    vpxor   %ymm0, %ymm0, %ymm0
    movq    %r11, %rax
    shrq    $2, %rax           # number of 4-double chunks

.Lclear_vec:
    vmovupd %ymm0, (%rcx)
    addq    $32, %rcx
    decq    %rax
    jnz     .Lclear_vec

.Lclear_tail:
    # Scalar tail: m - (m & ~3) elements
    movq    %r12, %rax
    subq    %r15, %rax         # rax = m - (m & ~3)
    testq   %rax, %rax
    jz      .Lmain_start

.Lclear_tail_loop:
    movq    $0, (%rcx)
    addq    $8, %rcx
    decq    %rax
    jnz     .Lclear_tail_loop

.Lmain_start:
    # --- Phase 2: Main row loop over n rows ---
    # %rsi = remaining rows
    # %rdx = pointer to current row of A
    # %r10 = pointer to current r[i]
    # %r8  = pointer to current q[i]
    # %r9  = p pointer (fixed)
    # %rcx = s pointer (fixed)
    # %r15 = m & ~3 (saved)

    testq   %rsi, %rsi
    jz      .Lend

.Lrow:
    # Initialize dot product accumulator ymm2 = 0.0
    vpxor   %ymm2, %ymm2, %ymm2

    # Load r[i] and broadcast
    vmovsd  (%r10), %xmm3
    vbroadcastsd %xmm3, %ymm3   # ymm3 = [r[i], r[i], r[i], r[i]]

    # Set up row pointers
    movq    %rdx, %rax          # rax = &A[i][0]
    movq    %r9, %r13           # r13 = p pointer
    movq    %rcx, %r14          # r14 = s pointer

    # Vector loop: process (m & ~3) elements in groups of 4
    movq    %r15, %rbx
    testq   %rbx, %rbx
    jz      .Lscalar_tail

.Lvec:
    # Load A[i][j..j+3]
    vmovupd (%rax), %ymm4
    # Load p[j..j+3]
    vmovupd (%r13), %ymm5

    # ymm2 += A * p
    vmulpd  %ymm5, %ymm4, %ymm4 # ymm4 = A * p
    vaddpd  %ymm4, %ymm2, %ymm2 # ymm2 += A * p

    # s[j..j+3] += A * r[i]
    vmulpd  %ymm3, %ymm4, %ymm4 # ymm4 = A * r[i]
    vmovupd (%r14), %ymm5       # load current s values
    vaddpd  %ymm4, %ymm5, %ymm5 # s += A * r[i]
    vmovupd %ymm5, (%r14)       # store back

    # Advance pointers
    addq    $32, %rax
    addq    $32, %r13
    addq    $32, %r14

    subq    $4, %rbx
    jnz     .Lvec

    # Reduce ymm2 to scalar
    vextractf128 $1, %ymm2, %xmm4
    vaddpd    %xmm2, %xmm4, %xmm4  # xmm4 = sum of all 4 doubles
    movapd    %xmm4, %xmm2         # move result to xmm2 (low half)

.Lscalar_tail:
    # Scalar part for remaining elements
    # After vector loop, rax = &A[i][(m&~3)], r13 = &p[(m&~3)], r14 = &s[(m&~3)]
    # We need to process m - (m&~3) more elements.
    movq    %r12, %rax
    subq    %r15, %rax             # rax = number of scalar elements

    testq   %rax, %rax
    jz      .Lstore_q

.Lscalar_loop:
    # Load A[i][j]
    vmovsd  (%rdx), %xmm4
    # Actually rdx is the start of the row, but we've already advanced rax past the vector part
    # Let me use a different approach: we need to compute the offset
    # The current position in A is rdx + (m&~3)*8 + scalar_processed*8
    # But it's easier to just use the pointers we've been tracking
    # Actually, let me reconsider: after the vector loop, we should have pointers at the right place
    # Let me use separate tracking for the scalar tail

    # Let me redo this more carefully
    # I'll use rax as the count of remaining scalar elements
    # and use separate pointers for A, p, s in the scalar part

    # Actually, the issue is that in the vector loop I used rax as the A pointer
    # and advanced it. So after the vector loop, rax points past the vector part.
    # Let me just use that.

    # But wait, I overwrote rax with the count. Let me save the pointers differently.

    # Let me restart the scalar tail logic:
    # Save the fact that we need to process (m - (m&~3)) elements
    # Use the pointers that were at the end of the vector loop
    # But I overwrote rax, r13, r14... no, I only overwrote rax with the count
    # r13 and r14 should still point to the right places if I saved them properly

    # Let me just be explicit: in the scalar loop, I'll load from the current positions
    # of A (which I'll track), p, and s

    # Actually, let me simplify: I'll use rax as the A pointer for the scalar part,
    # and use separate counters for p and s offsets

    # Let me just rewrite the scalar part cleanly:
    # The scalar elements are at indices (m&~3) to m-1
    # A offset: (m&~3)*8 to (m-1)*8 from rdx
    # p offset: (m&~3)*8 to (m-1)*8 from r9
    # s offset: (m&~3)*8 to (m-1)*8 from rcx

    # Let me use rax as an index offset
    movq    %r15, %rax             # rax = (m&~3), the starting index
    movq    %r12, %r11             # r11 = m, the ending index

.Lscalar_loop2:
    # A offset = rax * 8 from rdx
    # p offset = rax * 8 from r9
    # s offset = rax * 8 from rcx
    vmovsd  (%rdx, %rax, 8), %xmm4  # A[i][rax]
    vmulpd  %xmm4, %xmm4, %xmm4     # temp, we'll multiply by p next
    # Actually, let me do this step by step:
    # dot += A[i][j] * p[j]
    # s[j] += A[i][j] * r[i]
    vmovsd  (%r9, %rax, 8), %xmm5   # p[j]
    vmulpd  %xmm5, %xmm4, %xmm5     # xmm5 = A[i][j] * p[j]
    vaddpd  %xmm5, %xmm2, %xmm2     # dot += A[i][j] * p[j]

    vmulpd  %ymm3, %xmm4, %xmm5     # xmm5 = A[i][j] * r[i] (only low 64 bits matter)
    vmovsd  (%rcx, %rax, 8), %xmm6  # s[j]
    vaddpd  %xmm5, %xmm6, %xmm6     # s[j] += A[i][j] * r[i]
    vmovsd  %xmm6, (%rcx, %rax, 8)  # store back

    incq    %rax
    cmpq    %r11, %rax
    jne     .Lscalar_loop2

.Lstore_q:
    # Store the dot product to q[i]
    vmovsd  %xmm2, (%r8)

    # Advance to next row
    leaq    (%r12, %rdx, 8), %rdx   # rdx = &A[i+1][0]
    addq    $8, %r10                 # r10 = &r[i+1]
    addq    $8, %r8                  # r8 = &q[i+1]
    decq    %rsi
    jnz     .Lrow

.Lend:
    vzeroupper
    ret

.size bicg, .-bicg
