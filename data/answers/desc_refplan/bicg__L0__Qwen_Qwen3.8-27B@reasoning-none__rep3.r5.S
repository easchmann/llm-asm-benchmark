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
    # Need to compute A * r[i] separately
    vmovupd (%rax), %ymm4       # reload A[i][j..j+3]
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
    # We need to process m - (m&~3) more elements.
    # Use the pointers that were at the end of the vector loop (or start if m<4)
    # r13 and r14 should be at the right positions (past vector part or at start)
    # rax was last used as vector loop counter, so we need to recompute

    # Number of scalar elements to process
    movq    %r12, %rax
    subq    %r15, %rax             # rax = m - (m & ~3)

    testq   %rax, %rax
    jz      .Lstore_q

    # Save current scalar element index
    movq    %r15, %rbx             # rbx = starting index (m&~3)

.Lscalar_loop:
    # A[i][rbx], p[rbx], s[rbx]
    # Compute offsets: rbx * 8
    # A pointer: rdx + rbx*8
    # p pointer: r9 + rbx*8
    # s pointer: rcx + rbx*8

    vmovsd  (%rdx, %rbx, 8), %xmm4  # A[i][rbx]
    vmovsd  (%r9, %rbx, 8), %xmm5   # p[rbx]
    vmulpd  %xmm5, %xmm4, %xmm5     # xmm5 = A[i][rbx] * p[rbx]
    vaddpd  %xmm5, %xmm2, %xmm2     # dot += A[i][rbx] * p[rbx]

    vmulpd  %ymm3, %xmm4, %xmm5     # xmm5 = A[i][rbx] * r[i] (low 64 bits)
    vmovsd  (%rcx, %rbx, 8), %xmm6  # s[rbx]
    vaddpd  %xmm5, %xmm6, %xmm6     # s[rbx] += A[i][rbx] * r[i]
    vmovsd  %xmm6, (%rcx, %rbx, 8)  # store back

    incq    %rbx
    decq    %rax
    jnz     .Lscalar_loop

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
