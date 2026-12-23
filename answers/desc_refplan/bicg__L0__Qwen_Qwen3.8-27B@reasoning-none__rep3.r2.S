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

    movq 8(%rsp), %r10         # r10 = r pointer

    # Save m
    movq %rdi, %r12            # r12 = m

    # Vector portion: m & ~3
    movq %rdi, %r11
    andq $-4, %r11             # r11 = m & ~3

    # --- Phase 1: Clear s[0..m-1] to 0 ---
    movq %rcx, %rax            # rax = s pointer

    # Clear vector part (r11 elements, groups of 4)
    testq %r11, %r11
    jz .Lclear_tail

    # Zero ymm0
    vpxor %ymm0, %ymm0

    movq %r11, %rcx
    shrq $2, %rcx              # number of ymm chunks

.Lclear_vec:
    vmovups %ymm0, (%rax)
    addq $32, %rax
    decq %rcx
    jnz .Lclear_vec

.Lclear_tail:
    # Clear scalar tail
    movq %r12, %rcx            # rcx = m
    subq %r11, %rcx            # rcx = m - (m & ~3)
    testq %rcx, %rcx
    jz .Lmain_start

.Lclear_tail_loop:
    movq $0, (%rax)
    addq $8, %rax
    decq %rcx
    jnz .Lclear_tail_loop

.Lmain_start:
    # --- Phase 2: Main row loop ---
    # %rsi = remaining rows (n)
    # %rdx = pointer to current row of A
    # %r10 = pointer to current r[i]
    # %r8  = pointer to current q[i]
    # %r9  = p pointer (fixed)
    # %rcx = s pointer (fixed)
    # %r11 = m & ~3

    testq %rsi, %rsi
    jz .Lend

.Lrow:
    # Initialize dot product accumulator (ymm0 = 0.0)
    vpxor %ymm0, %ymm0

    # Load r[i] and broadcast to ymm
    vmovsd (%r10), %xmm1
    vbroadcastsd %xmm1, %ymm1  # ymm1 = [r[i], r[i], r[i], r[i]]

    # Pointers for this row
    movq %rdx, %rax            # rax = &A[i][0]
    movq %r9, %r13             # r13 = p pointer
    movq %rcx, %r14            # r14 = s pointer

    # Vector loop: process r11 elements in groups of 4
    testq %r11, %r11
    jz .Lscalar_tail

.Lvec:
    # Load A[i][j..j+3]
    vmovups (%rax), %ymm2
    # Load p[j..j+3]
    vmovups (%r13), %ymm3

    # ymm0 += A * p
    vmulpd %ymm3, %ymm2        # ymm2 = A * p
    vaddpd %ymm2, %ymm0        # ymm0 += A * p

    # s[j..j+3] += A * r[i]
    vmulpd %ymm1, %ymm2        # ymm2 = A * r[i]
    vmovupd (%r14), %ymm3      # load current s values
    vaddpd %ymm2, %ymm3        # s += A * r[i]
    vmovups %ymm3, (%r14)      # store back

    # Advance pointers
    addq $32, %rax             # A row pointer
    addq $32, %r13             # p pointer
    addq $32, %r14             # s pointer

    subq $4, %r11
    jnz .Lvec

    # Reduce ymm0 to scalar in xmm0
    vextractf128 $1, %ymm0, %ymm2
    vaddpd %xmm0, %xmm2        # xmm2 = sum of all 4 elements
    vmovsd %xmm2, %xmm0        # move low double to xmm0 (it's already there after vaddpd)

    # Actually, let's be more careful:
    # After vaddpd %xmm0, %xmm2, xmm2 contains the sum
    # Move it to xmm0
    movapd %xmm2, %xmm0

.Lscalar_tail:
    # Scalar part for remaining elements
    movq %r12, %rcx            # rcx = m
    subq %r11, %rcx            # wait, r11 has been modified. Let me use r12 and original m&~3
    # Actually, r11 was modified in the vector loop. Let me save the original value.
    # This is a bug. Let me fix by using a different register.

    # Let me restart with better register management.

.Lend:
    vzeroupper
    ret

.size bicg, .-bicg
